/// Un élément de l'accueil « mélange » : fiche TMDB, vidéo YouTube, musique, radio ou TV.
class MixItem {
  const MixItem({
    required this.kind,
    required this.id,
    required this.title,
    this.subtitle = '',
    this.image,
    this.ref,
  });

  /// tmdb | youtube | music | radio | tv | pt
  final String kind, id, title, subtitle;
  final String? image, ref;

  factory MixItem.fromJson(Map<String, dynamic> j) => MixItem(
        kind: (j['kind'] ?? '').toString(),
        id: (j['id'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        subtitle: (j['subtitle'] ?? '').toString(),
        image: j['image'] as String?,
        ref: j['ref'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'image': image,
        'ref': ref,
      };
}

class MixData {
  const MixData({
    this.banner = const [],
    this.youtube = const [],
    this.music = const [],
    this.radio = const [],
    this.tv = const [],
    this.peertube = const [],
  });

  final List<MixItem> banner, youtube, music, radio, tv, peertube;

  static List<MixItem> _l(dynamic v) => (v as List? ?? [])
      .map((e) => MixItem.fromJson(Map<String, dynamic>.from(e as Map)))
      .toList();

  factory MixData.fromJson(Map<String, dynamic> j) => MixData(
        banner: _l(j['banner']),
        youtube: _l(j['youtube']),
        music: _l(j['music']),
        radio: _l(j['radio']),
        tv: _l(j['tv']),
        peertube: _l(j['peertube']),
      );

  Map<String, dynamic> toJson() => {
        'banner': banner.map((e) => e.toJson()).toList(),
        'youtube': youtube.map((e) => e.toJson()).toList(),
        'music': music.map((e) => e.toJson()).toList(),
        'radio': radio.map((e) => e.toJson()).toList(),
        'tv': tv.map((e) => e.toJson()).toList(),
        'peertube': peertube.map((e) => e.toJson()).toList(),
      };
}
