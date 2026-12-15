import 'package:flutter/foundation.dart';
import 'package:qr_code/core/services/api_provider/api_constants.dart';
import 'package:qr_code/core/services/api_provider/api_provider.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';

/// إعلان واحد من شؤون العاملين: نص + صورة (اختياري).
typedef NewsItem = ({String text, String? imageUrl});

class NewsRepo {
  /// الإعلانات من Trip/GetNews/{tenantName} (NewsText, NewsImage, MediaType).
  /// بترجّع null لو الطلب فشل، وقايمة فاضية لو مفيش إعلانات.
  static Future<List<NewsItem>?> getNews() async {
    try {
      final res = await ApiProvider.get(
        endPoint: '${ApiConstants.news}/${ApiConstants.newsTenant}',
        header: {
          'Authorization': 'Bearer ${SharedPref.getToken()}',
          'Accept': 'application/json',
        },
      );
      final body = res.data;
      final list = body is List
          ? body
          : body is Map
              ? (body['data'] as List? ?? [])
              : const [];
      final host = Uri.parse(ApiConstants.baseUrl).origin;
      final out = <NewsItem>[];
      for (final raw in list.whereType<Map>()) {
        // المفاتيح ممكن تيجي NewsText أو newsText
        final m = {for (final e in raw.entries) '${e.key}'.toLowerCase(): e.value};
        final text = '${m['newstext'] ?? ''}'.trim();
        var img = '${m['newsimage'] ?? ''}'.trim();
        // MediaType 2 غالبًا فيديو: مابنعرضهوش كصورة
        final isVideo = '${m['mediatype']}' == '2' ||
            RegExp(r'\.(mp4|mov|avi)$', caseSensitive: false).hasMatch(img);
        if (img.isEmpty || isVideo) {
          img = '';
        } else if (!img.startsWith('http')) {
          img = '$host/${img.replaceFirst(RegExp(r'^/+'), '')}';
        }
        if (text.isEmpty && img.isEmpty) continue;
        out.add((text: text, imageUrl: img.isEmpty ? null : img));
      }
      debugPrint('NEWS count=${out.length}');
      return out;
    } catch (e) {
      debugPrint('NEWS ERROR: $e');
      return null;
    }
  }
}
