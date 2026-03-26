# College Chatbot (Single Repository)

A unified repository containing a Next.js Admin Panel and a Flutter User App, sharing intent definitions and integrated with Firebase & Gemini AI.

## Repository Structure

- `/admin-web`: Next.js application for administrators to manage chatbot intents and responses.
- `/user-mobile`: Flutter application for students to chat with the AI assistant.
- `/shared`: Centralized definitions for intents (`intents.json`) and the Gemini system prompt (`prompt.txt`).
- `/firebase`: Configuration and security rules for the shared Firebase project.

## Getting Started

### 1. Firebase Setup
1. Create a Firebase project at [Firebase Console](https://console.firebase.google.com/).
2. Enable **Firestore Database** and **Authentication** (Email/Password).
3. Create a collection named `configs` and a document `app_configs` with a field `gemini_api_key`.
4. Deploy the rules from `firebase/firestore.rules`.

### 2. Admin Panel (Next.js)
```bash
cd admin-web
npm install
# Copy .env.local.example to .env.local and fill in your Firebase keys
npm run dev
```

### 3. User App (Flutter)
```bash
cd user-mobile
flutter pub get
# Add your google-services.json / GoogleService-Info.plist
flutter run
```

## Architecture
- **Intent Classification**: Handled by Gemini AI (Flash 1.5) within the Flutter app.
- **Source of Truth**: Firestore stores the verified responses mapped to each intent key.
- **Admin Control**: The Dashboard allows real-time updates to responses without requiring a mobile app redeploy.
