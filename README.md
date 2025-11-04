# SummaAI: Meeting Recorder & Summarizer

SummaAI adalah aplikasi mobile yang dibuat dengan Flutter untuk merekam, mentranskripsi, dan meringkas rapat atau percakapan audio secara otomatis menggunakan teknologi AI dari Google Cloud.

## Spesifikasi Teknis

Berikut adalah rincian teknologi, layanan, dan pustaka yang digunakan dalam proyek ini.

### Arsitektur & Layanan Utama

- **Platform**: Flutter
- **Backend**: Firebase (Cloud Functions, Firestore, Storage, Authentication)
- **Penyedia Layanan AI**: Google Cloud Platform

### Layanan Google Cloud & Firebase

- **Firebase Authentication**: Mengelola otentikasi pengguna melalui Email/Password dan Google Sign-In.
- **Cloud Firestore**: Database NoSQL untuk menyimpan metadata rekaman, termasuk judul, transkrip, ringkasan, dan action items.
- **Cloud Storage for Firebase**: Menyimpan file audio mentah yang direkam atau diunggah oleh pengguna.
- **Cloud Functions for Firebase (v2)**: Menjalankan logika backend secara serverless. Tiga fungsi utama yang digunakan:
  - `processAudio`: Dipicu saat file audio baru diunggah ke Storage. Fungsi ini melakukan konversi format audio menggunakan FFmpeg dan mengirimkannya ke Speech-to-Text API.
  - `generateSummary`: Dipicu saat dokumen di Firestore diperbarui (misalnya, saat transkrip baru dibuat atau ringkasan diminta). Fungsi ini memanggil Vertex AI untuk membuat ringkasan dan mengekstrak action items.
  - `retryAiProcessing`: Fungsi yang dapat dipanggil (callable) dari aplikasi untuk memicu ulang proses transkripsi atau ringkasan jika terjadi kegagalan.
- **Google Cloud Speech-to-Text API**: Mengonversi audio menjadi teks. Dikonfigurasi untuk Bahasa Indonesia dan mendukung identifikasi pembicara (speaker diarization).
- **Google Vertex AI**: Platform untuk mengakses model AI generatif. Proyek ini menggunakan model `gemini-2.5-pro` untuk membuat ringkasan dan mengekstrak action items dari transkrip.

### Frontend (Aplikasi Flutter)

- **Framework**: Flutter 3.x
- **Bahasa**: Dart
- **Manajemen State**: `provider`
- **Desain & Tema**: Material 3 dengan tema gelap sebagai default. Menggunakan `google_fonts` dengan font "Inter" untuk tipografi.
- **Pustaka (Plugins) Utama**:
  - `firebase_core`, `firebase_auth`, `cloud_firestore`, `firebase_storage`, `cloud_functions`: Integrasi dengan layanan Firebase.
  - `google_sign_in`: Untuk alur otentikasi Google.
  - `record`: Merekam audio dari mikrofon perangkat.
  - `audioplayers`: Memutar kembali file audio yang sudah direkam.
  - `file_picker` & `path`: Memilih file audio dari penyimpanan lokal perangkat.
  - `permission_handler`: Meminta izin mikrofon saat pertama kali merekam.
  - `provider`: Untuk manajemen state (misalnya, `AuthService`, `ThemeProvider`).
  - `intl`: Memformat tanggal dan waktu.
  - `uuid`: Membuat ID unik untuk setiap rekaman baru.
  - `flutter_staggered_animations`: Memberikan animasi pada daftar riwayat rekaman.
  - `share_plus`: Untuk fitur "Bagikan" konten ke aplikasi lain.
  - `shared_preferences`: Menyimpan preferensi tema (terang/gelap) pengguna.

### Model Data

Data rekaman disimpan di Firestore dalam koleksi `meetings` dengan struktur sebagai berikut:

- **id** (String): ID unik dokumen (dihasilkan oleh `uuid`).
- **title** (String): Judul rekaman yang diberikan oleh pengguna.
- **timestamp** (Timestamp): Waktu saat rekaman disimpan.
- **audioUrl** (String): URL download file audio di Firebase Storage.
- **transcript** (String): Teks transkrip yang dihasilkan oleh Speech-to-Text.
- **summary** (String): Ringkasan yang dihasilkan oleh Vertex AI (Gemini).
- **actionItems** (String): Daftar tugas yang diekstrak dari ringkasan oleh Vertex AI (Gemini).
- **userId** (String): ID pengguna dari Firebase Authentication untuk mengasosiasikan rekaman dengan pemiliknya.

---

## Penjelasan Kode (Code Comments)

Berikut adalah kumpulan komentar penting yang diekstrak dari kode sumber proyek.

### `functions/index.js`

```javascript
// v2 Function: Triggered when a new audio file is uploaded to Firebase Storage.
// Transcribes the audio using the Speech-to-Text API.
// If the audio is not in a supported format, it will be transcoded first using FFmpeg.

// Exit if it's not a relevant audio file.

// You can adjust this number if you know the number of speakers

// Check if transcoding is needed (e.g., for m4a files or if it's stereo)

// Download file from GCS

// Run FFmpeg to convert to mono WAV
// The -ac 1 flag forces mono audio
// The -ar 16000 flag sets the sample rate to 16000 Hz
// The -y flag overwrites output files without asking

// Upload transcoded file to GCS

// Clean up local temporary files

// Diarization available

// Diarization not available, fallback to simple transcript

// v2 Function: Triggered when a meeting document is updated in Firestore.
// Generates a summary from the transcript using the Gemini API via Vertex AI.

// Initialize Vertex AI

// Ensure this matches your function's region

// Instantiate the model

// Use gemini-2.5-pro for text generation

// Extract action items

// v2 Function: Callable function to retry AI processing for a meeting.

// Hanya reset ringkasan untuk memicu ulang generateSummary

// Default (atau jika task === 'transcribe') adalah mereset keduanya
```

### `lib/auth/auth_service.dart`

```dart
// Login dengan Email & Password

// Jika belum ada user, daftarkan user baru

// Tampilkan error lain

// Daftar dengan Email & Password

// Login dengan Google

// Trigger the authentication flow

// The user canceled the sign-in

// Obtain the auth details from the request

// Create a new credential

// Sign in to Firebase with the Google credential

// Catch any other exceptions from GoogleSignIn

// Logout
```

### `lib/main.dart`

```dart
// Akan dibuat oleh FlutterFire CLI

// Harap jalankan `flutterfire configure` untuk membuat file firebase_options.dart

// Gunakan ini sementara
```

### `lib/models/meeting.dart`

```dart
// Default value

// Konversi dari Firestore DocumentSnapshot ke objek Meeting

// Konversi dari objek Meeting ke Map untuk disimpan di Firestore

// copyWith method
```

### `lib/providers/theme_provider.dart`

```dart
// 0 for system, 1 for light, 2 for dark
```

### `lib/screens/auth_gate.dart`

```dart
// Pengguna sudah login

// Pengguna belum login
```

### `lib/screens/home_screen.dart`

```dart
// Simpan file yang dipilih dan tampilkan dialog judul

// Mencegah dialog ditutup dengan mengetuk di luar

// Kirim null saat batal

// Jika pengguna membatalkan, bersihkan file yang dipilih
```

### `lib/screens/login_screen.dart`

```dart
// Import SignUpScreen

// Placeholder for Google icon

// Kembali ke LoginScreen
```

### `lib/screens/meeting_detail_screen.dart`

```dart
// Import audioplayers

// Import cloud_functions

// Import share_plus

// Hapus dokumen dari Firestore

// Hapus file audio dari Storage

// Kembali ke halaman sebelumnya

// Tutup dialog

// Audio Player Controls
```

### `lib/screens/record_screen.dart`

```dart
// Corrected import

// Correctly initialized Firestore instance

// Toggle untuk ringkasan AI

// Gunakan nama file sementara, karena ID meeting baru dibuat saat menyimpan

// Validasi judul tidak boleh kosong

// Validasi judul unik

// 1. Buat dokumen awal di Firestore dengan status "processing"

// URL akan diisi setelah upload

// 2. Upload audio ke Firebase Storage dengan nama file = meetingId

// 3. Update dokumen dengan audioUrl final

// Kembali ke home screen

// Coba hapus dokumen jika proses gagal di tengah jalan
```

### `lib/services/storage_service.dart`

```dart
// Upload file audio dan dapatkan URL-nya

// Nama file sekarang ditentukan dari luar, misal: meetingId.m4a

// Upload ke Firebase Storage

// Dapatkan URL download

// Hapus file audio dari Firebase Storage berdasarkan URL-nya

// Gunakan refFromURL untuk mendapatkan StorageReference dari URL download
```

### `lib/widgets/custom_button.dart`

```dart
// Lebar penuh
```
