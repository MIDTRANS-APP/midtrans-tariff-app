/// Addresses the app reads. Nothing here is a copy of the tariff: the website's
/// published file is the single source of truth (owner ruling 2026-09-15), and the
/// app only bundles a snapshot of it so it works offline from the first launch.
class AppConfig {
  /// Google sign-in on Android (owner 2026-12-11): the Firebase project's Web client
  /// ID, which Google's own Android sign-in needs to hand back a Firebase ID token.
  /// It is a public identifier, not a secret.
  static const googleWebClientId =
      '681262761995-ngavk8ftalutcqi5lv01iv0harfois61.apps.googleusercontent.com';

  /// The thank-you email to a new account, sent by the MIDTRANS platform (V2).
  static const welcomeApi = 'https://app.midtrans.net/api/v2/public/tariff-app/welcome';

  /// The Syrian tariff as mid-trans.com publishes it (same file MIRA reads).
  static const tariffUrl =
      'https://www.mid-trans.com/reference/syrian-hs-code-tariff/syrian-hs-code-tariff.json';

  /// Public pages of the Syrian tariff on mid-trans.com.
  static const tariffPageAr = 'https://www.mid-trans.com/ar/customs-tariff/syria/';
  static const tariffPageEn = 'https://www.mid-trans.com/customs-tariff/syria/';

  /// MIRA's existing standalone chat page. Its origin is already allowed by MIRA,
  /// so the app opens it as is (owner 2026-10-22: no change to MIRA or the website).
  static const miraUrl = 'https://chat.midtrans.org/';

  /// MIRA's brain, called by the app's own chat screen (owner 2026-10-28: MIRA in the
  /// app's design). Requests carry [miraOrigin], the origin MIRA's server already allows.
  static const miraApi = 'https://api.midtrans.org/api/v1/chat/ask';
  static const miraOrigin = 'https://chat.midtrans.org';

  /// Which app MIRA is talking in (owner 2026-11-11: one MIRA for every app). MIRA's
  /// server keeps this app to the Syrian tariff and shipping quotes, and gives the GCC
  /// app's download link for the Gulf tariff.
  static const miraAppId = 'tariff_sy';

  /// Where the Desk sees this app's conversations come from: MIRA keeps one brain,
  /// one store and one set of visitor details for every app (owner 2026-11-10:
  /// «العقل و التخزين و تجميع المعلومات واحدة»); only the screen is the app's own.
  static const miraSourcePage = 'https://www.mid-trans.com/tariff-app/';

  /// MIDTRANS's public sea-freight prices, the same list MIRA quotes from (owner 2026-10-28).
  static const ratesApi = 'https://api.midtrans.org/api/v1/public/rates';

  /// The unified GCC tariff on mid-trans.com: given when someone asks about it explicitly;
  /// the app itself is for the Syrian tariff only (owner 2026-10-28).
  static const gccTariffAr = 'https://www.mid-trans.com/ar/gcc-customs-tariff/';
  static const gccTariffEn = 'https://www.mid-trans.com/gcc-customs-tariff/';

  /// MIDTRANS team on WhatsApp (the number MIRA's page uses), offered when MIRA hands over.
  static const whatsappUrl = 'https://wa.me/963930204408';

  /// Facebook sign-in shows once its Meta app (created from the owner's Meta account) is
  /// set in Firebase › Authentication › Facebook. Google and Apple need nothing here.
  static const facebookSignIn = true;

  /// Sign in with Apple on Android and Huawei (owner 2026-10-29: «عالج الكل»). Needs the
  /// Apple provider's OAuth code flow (team, key ID, private key) filled in Firebase.
  static const appleSignInAndroid = true; // Meta app 1089754473832330 "Syrian Customs Tariff"

  /// «اشحن هذه البضاعة» on code pages, saved codes and MIRA (phase 1 spec 2026-11-29).
  /// Off until MIRA's server accepts kind shipment_quote and a test request reaches the
  /// Desk and the CRM. Not const so tests can switch it on.
  /// A local preview turns it on with --dart-define=SHIP_REQUESTS=true.
  static bool shipRequests = const bool.fromEnvironment('SHIP_REQUESTS');

  /// The public sea price under the quantity, when one matches (spec §4.4). Off by default.
  static bool shipPriceHint = false;

  /// Days without ads after a shipping request (spec §10.3).
  static const shipQuietDays = 30;

  /// The authority the figures come from (linked, never imitated).
  static const authorityUrl = 'https://website.syrianborders.gov.sy/';

  /// The app's page on mid-trans.com, with the three store links (shared with a code).
  static const appPage = 'https://www.mid-trans.com/tariff-app/';
  static const appPageShort = 'mid-trans.com/tariff-app';

  /// The address the website gives for MIDTRANS SHIPPING AND SERVICES.
  static const contactEmail = 'info@mid-trans.com';

  /// Push topics: broadcast_sy and `broadcast_sy_<lang>` (the platform's super-admin sends to them;
  /// the GCC app uses gcc), so one app can be left out of a broadcast.
  static const pushApp = 'sy';

  static const privacyUrl = 'https://www.mid-trans.com/privacy-policy/';

  /// Snapshot bundled in the app, refreshed from [tariffUrl] when online.
  static const bundledTariffAsset = 'assets/data/syria-tariff.json.gz';

  /// How often the app checks the website for a newer file.
  static const refreshEvery = Duration(hours: 12);

  /// A download with fewer lines than this is treated as damaged (the tariff has about 6,200).
  static const minTariffRows = 5000;
}
