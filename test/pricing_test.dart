import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/services/pricing.dart';

void main() {
  const byMinute = PricingPolicy();
  const r15 = PricingPolicy(rounding: '15');

  test('billed minutes rounds up per policy', () {
    expect(Pricing.billedMinutes(61, byMinute), 2);
    expect(Pricing.billedMinutes(60, byMinute), 1);
    expect(Pricing.billedMinutes(16 * 60, r15), 30);
    expect(Pricing.billedMinutes(10, const PricingPolicy(minMinutes: 10)), 10);
  });

  test('play amount = minutes/60 * hourly with min amount', () {
    expect(Pricing.playAmount(90, 40, byMinute), 60);
    expect(Pricing.playAmount(3, 40, const PricingPolicy(minAmount: 10)), 10);
  });

  test('group pricing', () {
    const fixed = PricingPolicy(groupMode: 'fixed', groupValue: 10);
    const pct = PricingPolicy(groupMode: 'percent', groupValue: 25);
    expect(Pricing.effectiveHourly(40, 1, fixed), 40);
    expect(Pricing.effectiveHourly(40, 3, fixed), 60);
    expect(Pricing.effectiveHourly(40, 2, pct), 50);
  });

  test('invoice total never negative', () {
    expect(Pricing.invoiceTotal(40, 15, 5), 50);
    expect(Pricing.invoiceTotal(10, 0, 30), 0);
  });

  test('elapsed excludes paused time', () {
    expect(
      Pricing.elapsedSeconds(startMs: 0, nowMs: 3600000, pausedTotalMs: 600000),
      3000,
    );
    expect(
      Pricing.elapsedSeconds(startMs: 0, nowMs: 3600000, pausedAtMs: 3000000),
      3000,
    );
  });
}
