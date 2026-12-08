/// Checks for item photos before they are uploaded to Supabase Storage.
library;

import 'package:sat_core/sat_core.dart';

/// Largest photo staff can upload (5 MB). Phone photos are usually 2–4 MB.
const maxImageBytes = 5 * 1024 * 1024;

/// File types the app can show. HEIC (iPhone default) does not display in
/// browsers or older Android phones, so it is rejected with a hint.
const _contentTypes = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
};

/// Thrown when a picked file can't be used. [message] is shown to staff as is.
class ImageCheckException extends UserFacingException {
  const ImageCheckException(super.message);
}

/// Lower-case extension of [fileName] without the dot, or '' if it has none.
String imageExtension(String fileName) {
  final name = fileName.trim();
  final dot = name.lastIndexOf('.');
  if (dot <= 0 || dot == name.length - 1) return '';
  return name.substring(dot + 1).toLowerCase();
}

/// Content type for the upload, after checking type and size.
/// Throws [ImageCheckException] with a message for staff.
String checkItemImage({required String fileName, required int sizeBytes}) {
  final ext = imageExtension(fileName);
  if (ext == 'heic' || ext == 'heif') {
    throw const ImageCheckException(
        'iPhone HEIC photos are not supported. Please use a JPG or PNG photo.');
  }
  final type = _contentTypes[ext];
  if (type == null) {
    throw const ImageCheckException('Please choose a JPG, PNG or WEBP photo.');
  }
  if (sizeBytes <= 0) {
    throw const ImageCheckException(
        'This photo file is empty. Please choose another photo.');
  }
  if (sizeBytes > maxImageBytes) {
    final mb = (sizeBytes / (1024 * 1024)).toStringAsFixed(1);
    throw ImageCheckException(
        'This photo is $mb MB. Please choose one smaller than 5 MB.');
  }
  return type;
}

/// Unique storage path for a new photo, e.g. `items/1732790000000-123.jpg`.
/// Paths are never reused, so uploads don't need overwrite ("upsert") rights.
/// [folder] is `items` for product photos and `banners` for home banners.
String itemImagePath(String fileName, DateTime now, {String folder = 'items'}) {
  var ext = imageExtension(fileName);
  if (ext == 'jpeg') ext = 'jpg';
  final stamp = now.millisecondsSinceEpoch;
  final tag = (fileName.hashCode ^ now.microsecond).abs() % 1000000;
  return '$folder/$stamp-$tag.$ext';
}
