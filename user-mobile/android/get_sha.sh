#!/bin/bash

# Script to get SHA-1 and SHA-256 fingerprints for Google Sign-In
# These fingerprints need to be added to Firebase Console

echo "Getting SHA fingerprints for Google Sign-In..."
echo ""

# Default debug keystore location
DEBUG_KEYSTORE="$HOME/.android/debug.keystore"
DEBUG_KEYSTORE_PASS="android"
DEBUG_KEY_ALIAS="androiddebugkey"
DEBUG_KEY_PASS="android"

# Check if debug keystore exists
if [ ! -f "$DEBUG_KEYSTORE" ]; then
    echo "Debug keystore not found at $DEBUG_KEYSTORE"
    echo "Creating debug keystore..."
    keytool -genkey -v -keystore "$DEBUG_KEYSTORE" -alias "$DEBUG_KEY_ALIAS" -keyalg RSA -keysize 2048 -validity 10000 -storepass "$DEBUG_KEYSTORE_PASS" -keypass "$DEBUG_KEY_PASS" -dname "CN=Android Debug,O=Android,C=US"
fi

echo "=== SHA-1 Fingerprint (Debug) ==="
keytool -list -v -keystore "$DEBUG_KEYSTORE" -alias "$DEBUG_KEY_ALIAS" -storepass "$DEBUG_KEYSTORE_PASS" -keypass "$DEBUG_KEY_PASS" | grep -A 1 "SHA1:" | head -2

echo ""
echo "=== SHA-256 Fingerprint (Debug) ==="
keytool -list -v -keystore "$DEBUG_KEYSTORE" -alias "$DEBUG_KEY_ALIAS" -storepass "$DEBUG_KEYSTORE_PASS" -keypass "$DEBUG_KEY_PASS" | grep -A 1 "SHA256:" | head -2

echo ""
echo "=========================================="
echo "IMPORTANT: Add these fingerprints to Firebase Console:"
echo "1. Go to https://console.firebase.google.com/"
echo "2. Select your project: studentchatbot-1aeb8"
echo "3. Go to Project Settings > Your apps > Android app"
echo "4. Click 'Add fingerprint' and add both SHA-1 and SHA-256"
echo "=========================================="
