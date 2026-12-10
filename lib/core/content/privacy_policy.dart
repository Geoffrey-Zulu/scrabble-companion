/// In-app copy of the hosted policy (hosting/public/index.html). Keep the two
/// in sync.
abstract final class PrivacyPolicy {
  static const title = 'Privacy Policy';
  static const subtitle = 'Last updated: December 2026';

  static const sections = [
    PrivacySection(
      title: 'Offline first',
      body:
          'Scrabble Companion works fully without an internet connection. Your games, scores, word lookups, and settings are stored only on your device (and in your device backup, if you have Android backup or iCloud Backup turned on). They are never sent to us.',
    ),
    PrivacySection(
      title: 'Local data storage',
      body:
          'All game history and personal preferences are stored locally on your device. If Android backup or iCloud Backup is turned on, your phone may copy this data to your own Google or iCloud account backup so it can be restored on a new device. We cannot access this data on your device or in your backup.',
    ),
    PrivacySection(
      title: 'Advertising',
      body:
          'The app is free and shows a small banner ad on some screens, served by Google AdMob. When your device is online, Google’s Mobile Ads SDK may collect your device’s advertising ID (on Android, the advertising ID and app set ID; on iPhone, the IDFA only if you allow tracking, and otherwise the IDFV, an identifier limited to apps from the same developer), your IP address (used for approximate location), how you interact with ads, and diagnostic and performance information about the app, in order to show, measure, and improve ads and prevent fraud. Learn how Google uses this data at policies.google.com/technologies/partner-sites.',
    ),
    PrivacySection(
      title: 'Your ad choices',
      body:
          'If you are in the EEA, UK, or Switzerland, you are asked for consent before personalized ads are shown, and you can change your choice at any time in Settings → Ad privacy choices. On Android you can also reset or delete your advertising ID in your device’s privacy settings. On iPhone the app asks before allowing tracking; you can change that at any time in Settings → Privacy & Security → Tracking.',
    ),
    PrivacySection(
      title: 'Analytics & tracking',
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
          'If you choose to send feedback by email or WhatsApp, we will only use your contact details to respond to your enquiry. We do not share your contact information with third parties.',
    ),
    PrivacySection(
      title: 'Children’s privacy',
      body:
          'The app is not directed at children under 13 and does not knowingly collect personal information from them. The app has no accounts, so there is no online profile for a child to create.',
    ),
  ];
}

class PrivacySection {
  const PrivacySection({required this.title, required this.body});
  final String title;
  final String body;
}
