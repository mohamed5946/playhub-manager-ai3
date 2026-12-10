import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/core/anim.dart';
import 'package:playhub_manager/data/settings.dart';

void main() {
  test('anim_speed default is slow (current motion unchanged)', () {
    expect(Settings.get('anim_speed'), 'slow');
    expect(animScale(), 1.0);
  });

  test('anim speed scale mapping', () {
    expect(animScaleFor('slow'), 1.0);
    expect(animScaleFor('medium'), 0.65);
    expect(animScaleFor('fast'), 0.4);
    // unknown / legacy values fall back to slow, never crash
    expect(animScaleFor(''), 1.0);
    expect(animScaleFor('turbo'), 1.0);
  });

  test('scaled durations shrink with faster speeds', () {
    // slow keeps the current durations exactly
    expect((380 * animScaleFor('slow')).round(), 380);
    expect((900 * animScaleFor('medium')).round(), 585);
    expect((900 * animScaleFor('fast')).round(), 360);
    expect((360 * animScaleFor('fast')).round(), 144);
  });
}
