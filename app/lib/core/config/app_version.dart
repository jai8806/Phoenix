/// This build's version. Keep in step with `version:` in pubspec.yaml
/// (a test checks it). Bump both for every release.
const appVersion = '0.32.2';
const appBuild = 48;

/// Where the Android app looks for a newer version: a small JSON file the
/// release script publishes with the website, beside the APK.
const updateManifestUrl = 'https://phoenix-rvce.vercel.app/app/version.json';
