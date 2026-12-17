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

  /// The unified GCC customs tariff as mid-trans.com publishes it (same file MIRA reads).
  static const tariffUrl =
      'https://www.mid-trans.com/reference/gcc-customs-tariff/gcc-customs-tariff.json';

  /// Public pages of the GCC tariff on mid-trans.com (one page per code under these).
  static const tariffPageAr = 'https://www.mid-trans.com/ar/gcc-customs-tariff/';
  static const tariffPageEn = 'https://www.mid-trans.com/gcc-customs-tariff/';

  /// MIRA's existing standalone chat page. Its origin is already allowed by MIRA,
  /// so the app opens it as is (owner 2026-10-22: no change to MIRA or the website).
  static const miraUrl = 'https://chat.midtrans.org/';

  /// MIRA's brain, called by the app's own chat screen (owner 2026-10-28: MIRA in the
  /// app's design). Requests carry [miraOrigin], the origin MIRA's server already allows.
  static const miraApi = 'https://api.midtrans.org/api/v1/chat/ask';
  static const miraOrigin = 'https://chat.midtrans.org';

  /// Which app MIRA is talking in (owner 2026-11-11: one MIRA for every app). MIRA's
  /// server keeps this app to the GCC tariff and shipping quotes, and gives the Syrian
  /// app's download link for the Syrian tariff (MIRA docs/APP_MODES.md).
  static const miraAppId = 'tariff_gcc';

  /// Where the Desk sees this app's conversations come from: MIRA keeps one brain,
  /// one store and one set of visitor details for every app (owner 2026-11-10:
  /// «العقل و التخزين و تجميع المعلومات واحدة»); only the screen is the app's own.
  static const miraSourcePage = 'https://www.mid-trans.com/gcc-tariff-app/';

  /// MIDTRANS's public sea-freight prices, the same list MIRA quotes from (owner 2026-10-28).
  static const ratesApi = 'https://api.midtrans.org/api/v1/public/rates';

  /// The Syrian tariff on mid-trans.com and MIDTRANS's Syrian tariff app: given when
  /// someone asks about Syria (this app is for the GCC tariff, owner 2026-11-07).
  static const syriaTariffAr = 'https://www.mid-trans.com/ar/customs-tariff/syria/';
  static const syriaTariffEn = 'https://www.mid-trans.com/customs-tariff/syria/';
  static const syriaAppPage = 'https://www.mid-trans.com/tariff-app/';

  /// MIDTRANS team on WhatsApp, offered when MIRA hands over and on the request screens.
  /// The UAE number for Gulf customers (owner 2026-11-29: «+971 only»), the main WhatsApp
  /// number on mid-trans.com.
  static const whatsappUrl = 'https://wa.me/971552928560';

  /// Facebook sign-in shows once its Meta app (created from the owner's Meta account) is
  /// set in Firebase › Authentication › Facebook. Google and Apple need nothing here.
  /// GCC app: on (owner 2026-12-10). The Meta app 1089754473832330 lists
  /// com.midtrans.gcctariff as iOS bundle and Android package, with this app's Play
  /// signing key hash (its upload key is the Syrian one, already listed).
  static const facebookSignIn = true;

  /// Sign in with Apple on Android and Huawei (owner 2026-10-29: «عالج الكل»). Needs the
  /// Apple provider's OAuth code flow (team, key ID, private key) filled in Firebase.
  /// GCC app: on (owner 2026-12-10): both tariff apps are one Firebase project, so
  /// Android and Huawei use the same Apple Services ID as the Syrian app.
  static const appleSignInAndroid = true;

  /// «اشحن هذه البضاعة» on code pages, saved codes and MIRA (phase 1 spec 2026-11-29).
  /// Off until MIRA's server accepts kind shipment_quote and a test request reaches the
  /// Desk and the CRM. Not const so tests can switch it on.
  /// A local preview turns it on with --dart-define=SHIP_REQUESTS=true.
  static bool shipRequests = const bool.fromEnvironment('SHIP_REQUESTS');

  /// The public sea price under the quantity, when one matches (spec §4.4). Off by default.
  static bool shipPriceHint = false;

  /// Days without ads after a shipping request (spec §10.3).
  static const shipQuietDays = 30;

  /// The body behind the unified tariff (linked, never imitated): the GCC Secretariat.
  static const authorityUrl = 'https://www.gcc-sg.org/';

  /// The app's page on mid-trans.com, with the three store links (shared with a code).
  static const appPage = 'https://www.mid-trans.com/gcc-tariff-app/';
  static const appPageShort = 'mid-trans.com/gcc-tariff-app';

  /// The address the website gives for MIDTRANS SHIPPING AND SERVICES.
  static const contactEmail = 'info@mid-trans.com';

  /// Push topics: broadcast_gcc and `broadcast_gcc_<lang>` (the platform's super-admin sends to them;
  /// the Syrian app uses sy), so one app can be left out of a broadcast.
  static const pushApp = 'gcc';

  static const privacyUrl = 'https://www.mid-trans.com/privacy-policy/';

  /// Snapshot bundled in the app, refreshed from [tariffUrl] when online.
  static const bundledTariffAsset = 'assets/data/gcc-tariff.json.gz';

  /// Chapter sections and worldwide 6-digit HS wording, used only to help search.
  static const hsContextAsset = 'assets/data/hs-context.json.gz';

  /// How often the app checks the website for a newer file.
  static const refreshEvery = Duration(hours: 12);

  /// A download with fewer lines than this is treated as damaged (the tariff has about 13,400).
  static const minTariffRows = 12000;

  /// Review date of the snapshot in [bundledTariffAsset] (test/tariff_test.dart checks it).
  /// A saved copy older than this is set aside for the snapshot after an app update.
  static const bundledReviewedOn = '2026-09-23';
}
