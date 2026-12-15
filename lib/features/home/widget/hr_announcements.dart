import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_code/features/home/data/repo/news_repo.dart';

/// "إعلانات شؤون العاملين" في الرئيسية: كروت بتتقلب لوحدها كل 5 ثواني،
/// والضغط على الإعلان بيفتحه كامل (النص + الصورة).
class HrAnnouncements extends StatefulWidget {
  const HrAnnouncements({super.key});

  @override
  State<HrAnnouncements> createState() => _HrAnnouncementsState();
}

class _HrAnnouncementsState extends State<HrAnnouncements> {
  List<NewsItem>? _news; // null = لسه بيحمّل
  final _page = PageController();
  int _index = 0;
  Timer? _timer;

  static const _colors = [Color(0xFFF97316), Color(0xFFC2410C)];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final news = await NewsRepo.getNews();
    if (!mounted) return;
    setState(() => _news = news ?? []);
    _timer?.cancel();
    if ((_news?.length ?? 0) > 1) {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!_page.hasClients) return;
        final next = (_index + 1) % _news!.length;
        _page.animateToPage(next,
            duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    super.dispose();
  }

  void _open(NewsItem n) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                const Icon(Icons.campaign_rounded, color: Color(0xFFF97316)),
                const SizedBox(width: 8),
                Text('إعلان من شؤون العاملين',
                    style: Theme.of(ctx).textTheme.bodyLarge?.copyWith(fontSize: 17)),
              ]),
              const SizedBox(height: 14),
              if (n.imageUrl != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.network(n.imageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink()),
                ),
                const SizedBox(height: 14),
              ],
              Text(n.text, style: const TextStyle(fontSize: 15, height: 1.6)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(NewsItem n) {
    return GestureDetector(
      onTap: () => _open(n),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: _colors),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
                color: _colors.first.withValues(alpha: 0.35),
                blurRadius: 14,
                offset: const Offset(0, 6)),
          ],
        ),
        child: Stack(
          children: [
            // أيقونة كبيرة باهتة في الخلفية للزينة
            const PositionedDirectional(
              end: -14,
              bottom: -18,
              child: Icon(Icons.campaign_rounded, size: 110, color: Colors.white12),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  if (n.imageUrl != null) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(n.imageUrl!,
                          width: 72,
                          height: 72,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink()),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text('📢 شؤون العاملين',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(height: 6),
                        Text(n.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                height: 1.4)),
                        const SizedBox(height: 2),
                        const Text('اضغط للتفاصيل',
                            style: TextStyle(color: Colors.white70, fontSize: 11)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final news = _news;
    // لسه بيحمّل أو مفيش إعلانات: مابنعرضش حاجة عشان ميبقاش في مكان فاضي
    if (news == null || news.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        children: [
          SizedBox(
            height: 112,
            child: PageView.builder(
              controller: _page,
              itemCount: news.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) => _card(news[i]),
            ),
          ),
          if (news.length > 1) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < news.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _index ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _index
                          ? _colors.first
                          : _colors.first.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
