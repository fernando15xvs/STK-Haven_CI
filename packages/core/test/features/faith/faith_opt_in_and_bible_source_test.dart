import 'package:core/features/faith/application/faith_feature_policy.dart';
import 'package:core/features/faith/data/bible_public_domain_source.dart';
import 'package:test/test.dart';

void main() {
  group('FaithFeaturePolicy', () {
    test('faith off blocks Bible loading and daily content', () {
      expect(
        FaithFeaturePolicy.shouldLoadBible(faithEnabled: false),
        isFalse,
      );
      expect(
        FaithFeaturePolicy.shouldShowDailyVerse(
          faithEnabled: false,
          showDailyVerse: true,
        ),
        isFalse,
      );
      expect(
        FaithFeaturePolicy.shouldScheduleDailyVerseNotification(
          faithEnabled: false,
          notificationEnabled: true,
        ),
        isFalse,
      );
    });

    test('subpreferences only become effective after faith opt-in', () {
      expect(
        FaithFeaturePolicy.shouldShowDailyVerse(
          faithEnabled: true,
          showDailyVerse: true,
        ),
        isTrue,
      );
      expect(
        FaithFeaturePolicy.shouldScheduleDailyVerseNotification(
          faithEnabled: true,
          notificationEnabled: true,
        ),
        isTrue,
      );
    });
  });

  group('BiblePublicDomainSource', () {
    test('parses versioned RV1909 row and strips markup', () {
      final row = BiblePublicDomainSource.parseEntry({
        'title': 'Juan 1:1',
        'content':
            '<p><sup>1</sup>&nbsp;EN el principio era el Verbo.</p>',
      });

      expect(row, isNotNull);
      expect(row!.book, 'Juan');
      expect(row.chapter, 1);
      expect(row.verse, 1);
      expect(row.text, 'EN el principio era el Verbo.');
    });

    test('rejects zero chapter or verse numbers', () {
      for (final title in ['Juan 0:1', 'Juan 1:0']) {
        expect(BiblePublicDomainSource.parseEntry({'title': title, 'content': 'Texto'}), isNull);
      }
    });

    test('uses two pinned source candidates for first-load resilience', () {
      final candidates = BiblePublicDomainSource.sourceCandidatesForBook(43);

      expect(candidates, hasLength(2));
      expect(
        candidates.first.toString(),
        contains(
          'raw.githubusercontent.com/BibleAquifer/ReinaValera1909/'
          'v2026-09-18/spa/json/43.content.json',
        ),
      );
      expect(
        candidates.last.toString(),
        contains(
          'cdn.jsdelivr.net/gh/BibleAquifer/'
          'ReinaValera1909@v2026-09-18/spa/json/43.content.json',
        ),
      );
    });

    test('declares pinned public-domain source metadata', () {
      expect(BiblePublicDomainSource.translationName, 'Reina-Valera 1909');
      expect(BiblePublicDomainSource.sourceTag, 'v2026-09-18');
      expect(BiblePublicDomainSource.licenseName, contains('Public Domain'));
    });
  });
}
