/// Standard VAT rates of the six GCC states, each with the official page it was read
/// from and the day it was checked (owner 2026-12-14: «كل نسبة تُعرض مع رابط مصدرها
/// الرسمي وتاريخ التحقق منه»). Sources and quotes: store/vat-sources-2026-12-14.md.
/// Standard rates only: some goods are zero-rated or exempt in each state.
class GccVat {
  const GccVat({required this.code, required this.ar, required this.en, required this.percent, required this.source});

  /// ISO country code: SA, AE, BH, OM, QA, KW.
  final String code;
  final String ar;
  final String en;

  /// Standard VAT in percent; null where VAT is not in force.
  final double? percent;

  /// Official page the rate (or its absence) was read from.
  final String source;

  String name(String lang) => lang == 'en' ? en : ar;

  /// Day every rate below was checked against its source.
  static const checkedOn = '2026-12-14';

  static const all = [
    GccVat(code: 'SA', ar: 'السعودية', en: 'Saudi Arabia', percent: 15, source: 'https://zatca.gov.sa/en/RulesRegulations/VAT/Pages/default.aspx'),
    GccVat(code: 'AE', ar: 'الإمارات', en: 'UAE', percent: 5, source: 'https://tax.gov.ae/en/taxes/Vat.aspx'),
    GccVat(code: 'BH', ar: 'البحرين', en: 'Bahrain', percent: 10, source: 'https://www.mofne.gov.bh/fiscal-balance-program'),
    GccVat(code: 'OM', ar: 'عُمان', en: 'Oman', percent: 5, source: 'https://tms.taxoman.gov.om/portal/web/taxportal/vat-faqs'),
    GccVat(code: 'QA', ar: 'قطر', en: 'Qatar', percent: null, source: 'https://gta.gov.qa/en/taxes-info'),
    GccVat(code: 'KW', ar: 'الكويت', en: 'Kuwait', percent: null, source: 'https://www.state.gov/reports/2026-investment-climate-statements/kuwait'),
  ];

  /// The rule for the VAT base on imports: Unified GCC VAT Agreement, Article 28(1),
  /// as quoted in ZATCA's official imports guideline.
  static const baseSource = 'https://zatca.gov.sa/en/HelpCenter/guidelines/Documents/Guideline-on-Imports-and-Exports-under-VAT-Provision.pdf';
}

/// What an import costs in one state, in USD, before excise tax and service charges.
class LandedCost {
  const LandedCost({required this.customsValue, required this.duty, required this.vat, required this.state});
  final double customsValue;
  final double duty;

  /// Null where the state has no VAT.
  final double? vat;
  final GccVat state;

  double get total => customsValue + duty + (vat ?? 0);
}

/// Customs value (CIF) + duty, then VAT on (CIF + duty): Article 28(1) of the Unified
/// GCC VAT Agreement puts customs duty (and excise, not known here) into the VAT base.
LandedCost landedCost(double customsValue, double duty, GccVat state) {
  final p = state.percent;
  return LandedCost(
    customsValue: customsValue,
    duty: duty,
    vat: p == null ? null : (customsValue + duty) * p / 100,
    state: state,
  );
}
