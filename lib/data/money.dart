/// Money as MIDTRANS writes it: «USD 7,884» — the ISO code first, ASCII digits, comma
/// thousands, the decimals as given (never rounded, never converted). Used by the
/// shipping request screens; the older screens move to it with MIRA's feeText.
String usd(num amount) {
  final raw = amount.toString();
  final neg = raw.startsWith('-');
  final body = neg ? raw.substring(1) : raw;
  final dot = body.indexOf('.');
  final whole = dot < 0 ? body : body.substring(0, dot);
  var frac = dot < 0 ? '' : body.substring(dot);
  if (frac == '.0') frac = '';
  final b = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) b.write(',');
    b.write(whole[i]);
  }
  return 'USD ${neg ? '-' : ''}$b$frac';
}
