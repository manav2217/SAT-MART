import 'package:flutter_test/flutter_test.dart';
import 'package:owner_dashboard/image_upload.dart';
import 'package:sat_core/sat_core.dart';

void main() {
  group('imageExtension', () {
    test('normal names', () {
      expect(imageExtension('atta.jpg'), 'jpg');
      expect(imageExtension('ATTA.JPEG'), 'jpeg');
      expect(imageExtension('my.photo.final.png'), 'png');
    });

    test('no usable extension', () {
      expect(imageExtension('photo'), '');
      expect(imageExtension('photo.'), '');
      expect(imageExtension('.hidden'), '');
      expect(imageExtension(''), '');
    });

    test('surrounding spaces are ignored', () {
      expect(imageExtension(' a.png '), 'png');
    });
  });

  group('checkItemImage', () {
    test('accepted types and their content type', () {
      expect(checkItemImage(fileName: 'a.jpg', sizeBytes: 1000), 'image/jpeg');
      expect(checkItemImage(fileName: 'a.JPEG', sizeBytes: 1000), 'image/jpeg');
      expect(checkItemImage(fileName: 'a.png', sizeBytes: 1000), 'image/png');
      expect(checkItemImage(fileName: 'a.webp', sizeBytes: 1000), 'image/webp');
    });

    test('exactly 5 MB is allowed, one byte more is not', () {
      expect(checkItemImage(fileName: 'a.jpg', sizeBytes: maxImageBytes),
          'image/jpeg');
      expect(
          () => checkItemImage(fileName: 'a.jpg', sizeBytes: maxImageBytes + 1),
          throwsA(isA<ImageCheckException>()
              .having((e) => e.message, 'message', contains('5.0 MB'))));
    });

    test('big file message shows its size', () {
      expect(
          () => checkItemImage(fileName: 'a.jpg', sizeBytes: 12 * 1024 * 1024),
          throwsA(isA<ImageCheckException>()
              .having((e) => e.message, 'message', contains('12.0 MB'))));
    });

    test('empty file', () {
      expect(() => checkItemImage(fileName: 'a.jpg', sizeBytes: 0),
          throwsA(isA<ImageCheckException>()));
    });

    test('iPhone HEIC gets a specific hint', () {
      for (final n in ['IMG_0001.HEIC', 'x.heif']) {
        expect(
            () => checkItemImage(fileName: n, sizeBytes: 1000),
            throwsA(isA<ImageCheckException>()
                .having((e) => e.message, 'message', contains('HEIC'))));
      }
    });

    test('other files are rejected', () {
      for (final n in ['a.gif', 'a.pdf', 'a.svg', 'a', 'a.jpg.exe']) {
        expect(() => checkItemImage(fileName: n, sizeBytes: 1000),
            throwsA(isA<ImageCheckException>()), reason: n);
      }
    });

    test('messages are shown to staff as is', () {
      try {
        checkItemImage(fileName: 'a.gif', sizeBytes: 10);
        fail('should throw');
      } on ImageCheckException catch (e) {
        expect(userMessageFor(e), 'Please choose a JPG, PNG or WEBP photo.');
      }
    });
  });

  group('itemImagePath', () {
    final now = DateTime.fromMillisecondsSinceEpoch(1732790000000);

    test('lives in items/ with a normalised extension', () {
      expect(itemImagePath('Atta.JPEG', now),
          matches(RegExp(r'^items/1732790000000-\d+\.jpg$')));
      expect(itemImagePath('a.png', now), endsWith('.png'));
    });

    test('never contains the original name (spaces, unicode)', () {
      final p = itemImagePath('मेरी फोटो (1).png', now);
      expect(p, matches(RegExp(r'^items/\d+-\d+\.png$')));
    });

    test('different files at the same moment get different paths', () {
      expect(itemImagePath('a.jpg', now), isNot(itemImagePath('b.jpg', now)));
    });

    test('banners go to their own folder', () {
      expect(itemImagePath('wide.png', now, folder: 'banners'),
          matches(RegExp(r'^banners/\d+-\d+\.png$')));
    });

    test('same file later gets a new path (no overwrite needed)', () {
      expect(itemImagePath('a.jpg', now),
          isNot(itemImagePath('a.jpg', now.add(const Duration(seconds: 1)))));
    });
  });
}
