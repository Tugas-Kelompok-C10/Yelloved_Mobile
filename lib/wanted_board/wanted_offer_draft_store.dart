import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

class WantedOfferDraft {
  const WantedOfferDraft({
    required this.price,
    required this.message,
    this.photoName,
    this.photoBytes,
  });

  final String price;
  final String message;
  final String? photoName;
  final Uint8List? photoBytes;

  Map<String, Object?> toJson() => {
    'price': price,
    'message': message,
    'photo_name': photoName,
    'photo_bytes': photoBytes == null ? null : base64Encode(photoBytes!),
  };

  factory WantedOfferDraft.fromJson(Map<String, dynamic> json) {
    final encodedBytes = json['photo_bytes'] as String?;
    return WantedOfferDraft(
      price: json['price'] as String? ?? '',
      message: json['message'] as String? ?? '',
      photoName: json['photo_name'] as String?,
      photoBytes: encodedBytes == null ? null : base64Decode(encodedBytes),
    );
  }
}

class WantedOfferDraftStore {
  const WantedOfferDraftStore();

  String key({required String ownerId, required String wantedPostId}) =>
      'wanted_offer_draft_v1_${Uri.encodeComponent(ownerId)}_${Uri.encodeComponent(wantedPostId)}';

  Future<WantedOfferDraft?> read(String key) async {
    final preferences = await SharedPreferences.getInstance();
    final encoded = preferences.getString(key);
    if (encoded == null) return null;
    try {
      return WantedOfferDraft.fromJson(
        jsonDecode(encoded) as Map<String, dynamic>,
      );
    } on FormatException {
      await preferences.remove(key);
      return null;
    } on TypeError {
      await preferences.remove(key);
      return null;
    }
  }

  Future<void> write(String key, WantedOfferDraft draft) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(key, jsonEncode(draft.toJson()));
  }

  Future<void> delete(String key) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(key);
  }
}
