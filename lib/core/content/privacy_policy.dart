abstract final class PrivacyPolicy {
  static const title = 'Privacy Policy';
  static const subtitle = 'Last updated: December 2026';

  static const sections = [
    PrivacySection(
      title: 'Offline First',
      body:
          'Scrabble Companion works fully without an internet connection. Your games, scores, word lookups, and settings never leave your device.',
    ),
    PrivacySection(
      title: 'Local Data Storage',
      body:
          'All game history and personal preferences are stored locally on your device. This data remains on your phone and is not accessible by us.',
    ),
    PrivacySection(
      title: 'Advertising',
      body:
          'The app is free and shows a small banner ad on some screens, served by Google AdMob. When your device is online, AdMob may collect your device’s advertising ID, IP address (used for approximate location), and how you interact with ads, in order to show and measure ads and prevent fraud. Learn how Google uses this data at policies.google.com/technologies/partner-sites.',
    ),
    PrivacySection(
      title: 'Your Ad Choices',
      body:
          'If you are in the EEA, UK, or Switzerland, you are asked for consent before personalized ads are shown, and you can change your choice at any time in Settings → Ad privacy choices. On Android you can also reset or delete your advertising ID in your device’s privacy settings.',
    ),
    PrivacySection(
      title: 'Analytics & Tracking',
      body:
          'We do not run any analytics or tracking of our own. Google AdMob, described above, is the only third-party service in the app.',
    ),
    PrivacySection(
      title: 'Permissions',
      body:
          'The app uses internet access only to load ads. We do not access your contacts, location, camera, or microphone.',
    ),
    PrivacySection(
      title: 'Feedback',
      body:
          'If you choose to send feedback via email, we will only use your email address to respond to your inquiry. We do not share your contact information with third parties.',
    ),
  ];
}

class PrivacySection {
  const PrivacySection({required this.title, required this.body});
  final String title;
  final String body;
}
