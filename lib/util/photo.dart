import 'dart:typed_data';

/// The largest photo the server keeps (the avatars bucket's own limit).
const maxPhotoBytes = 2 * 1024 * 1024;

/// What kind of picture a file really is, judged by its first bytes rather
/// than its name. Null when it isn't one of the kinds a profile photo can be
/// (JPG, PNG or WebP).
({String mime, String extension})? photoType(Uint8List bytes) {
  bool startsWith(List<int> signature, [int at = 0]) {
    if (bytes.length < at + signature.length) return false;
    for (var i = 0; i < signature.length; i++) {
      if (bytes[at + i] != signature[i]) return false;
    }
    return true;
  }

  if (startsWith(const [0xFF, 0xD8, 0xFF])) {
    return (mime: 'image/jpeg', extension: 'jpg');
  }
  if (startsWith(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return (mime: 'image/png', extension: 'png');
  }
  // "RIFF" <size> "WEBP"
  if (startsWith(const [0x52, 0x49, 0x46, 0x46]) &&
      startsWith(const [0x57, 0x45, 0x42, 0x50], 8)) {
    return (mime: 'image/webp', extension: 'webp');
  }
  return null;
}
