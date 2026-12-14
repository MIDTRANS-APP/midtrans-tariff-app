import 'package:flutter_test/flutter_test.dart';
import 'package:midtrans_gcc_tariff/data/vat.dart';

void main() {
  GccVat state(String c) => GccVat.all.firstWhere((s) => s.code == c);

  test('six GCC states, each with an official https source', () {
    expect(GccVat.all.map((s) => s.code), ['SA', 'AE', 'BH', 'OM', 'QA', 'KW']);
    expect(GccVat.all.every((s) => s.source.startsWith('https://')), isTrue);
    expect(GccVat.checkedOn, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
  });

  test('standard rates as checked on 2026-12-14', () {
    expect(state('SA').percent, 15);
    expect(state('AE').percent, 5);
    expect(state('BH').percent, 10);
    expect(state('OM').percent, 5);
    expect(state('QA').percent, isNull);
    expect(state('KW').percent, isNull);
  });

  test('VAT is charged on customs value plus duty (Article 28)', () {
    final c = landedCost(10000, 500, state('SA'));
    expect(c.vat, closeTo(1575, 1e-9)); // 15% of 10,500
    expect(c.total, closeTo(12075, 1e-9));
  });

  test('no VAT where none is in force', () {
    final c = landedCost(10000, 500, state('KW'));
    expect(c.vat, isNull);
    expect(c.total, 10500);
  });

  test('zero duty still gets VAT on the customs value', () {
    expect(landedCost(2000, 0, state('BH')).vat, closeTo(200, 1e-9));
  });
}
