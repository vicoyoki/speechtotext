const {onObjectFinalized} = require("firebase-functions/v2/storage");
const {onDocumentUpdated} = require("firebase-functions/v2/firestore");
const {onCall} = require("firebase-functions/v2/https");
const {setGlobalOptions} = require("firebase-functions/v2");
const {initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const {getStorage} = require("firebase-admin/storage");
const speech = require("@google-cloud/speech");
const {VertexAI} = require("@google-cloud/vertexai");
const logger = require("firebase-functions/logger");
const path = require("path");
const os = require("os");
const fs = require("fs");
const { exec } = require("child_process");

initializeApp();

setGlobalOptions({ region: "us-central1" });

const db = getFirestore();
const speechClient = new speech.SpeechClient();
const storage = getStorage();

exports.processAudio = onObjectFinalized(async (event) => {
  const filePath = event.data.name;
  const contentType = event.data.contentType;
  const bucketName = event.data.bucket;
  const bucket = storage.bucket(bucketName);

  logger.log(`Triggered for file: ${filePath}, ContentType: ${contentType}, Bucket: ${bucketName}`);

  if (!filePath.startsWith("audio/")) {
    return logger.log("Not an audio file, skipping.");
  }

  const parts = filePath.split("/");
  const documentId = parts[parts.length - 1].split(".")[0];

  logger.log(`Processing audio for document: ${documentId}`);

  let gcsUri = `gs://${bucketName}/${filePath}`;
  let config = {
    sampleRateHertz: 16000,
    languageCode: "id-ID",
    audioChannelCount: 1,
    enableSpeakerDiarization: true,
    diarizationSpeakerCount: 2, 
  };
  let needsCleanup = false;
  let cleanupFile = null;

  if (contentType === "video/mp4" || filePath.toLowerCase().endsWith(".m4a") || contentType.startsWith("audio/")) {
    logger.log(`Transcoding needed for ${filePath} using FFmpeg.`);

    const tempFilePath = path.join(os.tmpdir(), documentId + '_original');
    const transcodedFilePath = path.join(os.tmpdir(), documentId + '.wav');
    const outputDir = "transcoded/";
    const outputFileName = `${documentId}.wav`;
    const outputPath = path.join(outputDir, outputFileName);
    const outputUri = `gs://${bucketName}/${outputPath}`;

    try {
      await bucket.file(filePath).download({ destination: tempFilePath });
      logger.log(`File ${filePath} downloaded to ${tempFilePath}`);

      const ffmpegCommand = `./bin/ffmpeg -i ${tempFilePath} -ac 1 -ar 16000 -y ${transcodedFilePath}`;
      logger.log(`Executing FFmpeg command: ${ffmpegCommand}`);

      await new Promise((resolve, reject) => {
        exec(ffmpegCommand, (error, stdout, stderr) => {
          if (error) {
            logger.error(`FFmpeg stdout: ${stdout}`);
            logger.error(`FFmpeg stderr: ${stderr}`);
            return reject(new Error(`FFmpeg failed: ${error.message}`));
          }
          logger.log(`FFmpeg stdout: ${stdout}`);
          logger.log(`FFmpeg stderr: ${stderr}`);
          resolve();
        });
      });
      logger.log(`File transcoded to ${transcodedFilePath}`);

      await bucket.upload(transcodedFilePath, { destination: outputPath });
      logger.log(`Transcoded file uploaded to ${outputUri}`);

      gcsUri = outputUri;
      config.encoding = "LINEAR16";
      needsCleanup = true;
      cleanupFile = bucket.file(outputPath);

    } catch (error) {
      logger.error("Error during FFmpeg transcoding:", error);
      await db.collection("meetings").doc(documentId).update({
        transcript: "Error: Failed to transcode audio with FFmpeg.",
      });
      if (fs.existsSync(tempFilePath)) fs.unlinkSync(tempFilePath);
      if (fs.existsSync(transcodedFilePath)) fs.unlinkSync(transcodedFilePath);
      return;
    } finally {
      if (fs.existsSync(tempFilePath)) fs.unlinkSync(tempFilePath);
      if (fs.existsSync(transcodedFilePath)) fs.unlinkSync(transcodedFilePath);
    }
  } else {
    config.encoding = "LINEAR16";
  }

  const audio = { uri: gcsUri };
  const speechRequest = { audio: audio, config: config };

  try {
    const [operation] = await speechClient.longRunningRecognize(speechRequest);
    const [response] = await operation.promise();
    
    const result = response.results[response.results.length - 1];
    const wordsInfo = result.alternatives[0].words;
    
    let transcription = '';
    let currentSpeakerTag = 0;

    if (wordsInfo && wordsInfo.length > 0 && wordsInfo[0].speakerTag) {
      wordsInfo.forEach((wordInfo) => {
        if (wordInfo.speakerTag !== currentSpeakerTag) {
          transcription += `\n\nSpeaker ${wordInfo.speakerTag}: `;
          currentSpeakerTag = wordInfo.speakerTag;
        }
        transcription += `${wordInfo.word} `;
      });
    } else {
      transcription = response.results.map(res => res.alternatives[0].transcript).join('\n');
    }

    logger.log(`Transcription successful for ${documentId}`);

    await db.collection("meetings").doc(documentId).update({
      transcript: transcription || "Transcription failed or audio was empty.",
    });

    logger.log("Transcript saved to Firestore.");
  } catch (error) {
    logger.error("Error during transcription:", error);
    await db.collection("meetings").doc(documentId).update({
      transcript: "Error: Failed to process audio.",
    });
  } finally {
    if (needsCleanup && cleanupFile) {
      logger.log(`Cleaning up transcoded file: ${cleanupFile.name}`);
      await cleanupFile.delete();
    }
  }
});

exports.generateSummary = onDocumentUpdated({document: "meetings/{meetingId}", secrets: ["GEMINI_KEY"]}, async (event) => {
  const snap = event.data;
  if (!snap) {
    return logger.log("No data associated with the event.");
  }

  const newData = snap.after.data();
  const oldData = snap.before.data();

  const transcriptChanged = oldData.transcript !== newData.transcript;
  const summaryStatusChangedToPending = oldData.summary !== "Ringkasan sedang diproses..." && newData.summary === "Ringkasan sedang diproses...";
  const transcriptExists = newData.transcript && !newData.transcript.includes("Error");

  const shouldSummarize = transcriptExists && (transcriptChanged || summaryStatusChangedToPending);

  if (shouldSummarize) {
    const transcript = newData.transcript;
    const meetingId = event.params.meetingId;

    logger.log(`Generating summary for meeting: ${meetingId}`);
    logger.log("Attempting to call model.generateContent...");

    const vertex_ai = new VertexAI({
      project: process.env.GCLOUD_PROJECT,
      location: "us-central1", 
    });

    const model = vertex_ai.preview.getGenerativeModel({
      model: "gemini-2.5-pro", 
    });

    const prompt = `Buatkan ringkasan dari transkrip meeting berikut dalam beberapa poin penting:\n\n---\n${transcript}\n---`;

    try {
      const result = await model.generateContent(prompt);
      const response = await result.response;
      const summary = response.candidates[0].content.parts[0].text;

      const actionItemsPrompt = `Dari teks berikut, ekstrak daftar tugas atau action items dalam format bullet points:\n\n---\n${summary}\n---`;
      const actionItemsResult = await model.generateContent(actionItemsPrompt);
      const actionItemsResponse = await actionItemsResult.response;
      const actionItems = actionItemsResponse.candidates[0].content.parts[0].text;

      await db.collection("meetings").doc(meetingId).update({ 
        summary: summary,
        actionItems: actionItems,
      });
      logger.log(`Summary and action items for ${meetingId} created and saved.`);
    } catch (error) {
      logger.error("Error generating summary with Gemini via Vertex AI:", error);
      logger.error("Error stack:", error.stack);
      if (error.details) logger.error("Error details:", error.details);
      if (error.cause) logger.error("Error cause:", error.cause);
      await db.collection("meetings").doc(meetingId).update({ summary: "Failed to generate summary." });
    }
  }
});

exports.retryAiProcessing = onCall(async (request) => {
  const { meetingId, task } = request.data;

  if (!meetingId) {
    throw new functions.https.HttpsError('invalid-argument', 'The function must be called with a "meetingId".');
  }

  const meetingRef = db.collection("meetings").doc(meetingId);
  const meetingDoc = await meetingRef.get();

  if (!meetingDoc.exists) {
    throw new functions.https.HttpsError('not-found', `Meeting with ID ${meetingId} not found.`);
  }

  if (task === 'summarize') {
    await meetingRef.update({
      summary: "Ringkasan sedang diproses...",
    });
    return { result: `Retrying summary for meeting ${meetingId}` };
  } else {
    await meetingRef.update({
      transcript: "Transkripsi sedang diproses...",
      summary: "Ringkasan sedang diproses...",
    });
    return { result: `Retrying all AI processing for meeting ${meetingId}` };
  }
});