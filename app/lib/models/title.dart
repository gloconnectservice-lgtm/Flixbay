class TitleItem {
  const TitleItem({
    required this.id,
    required this.type,
    required this.title,
    required this.year,
    required this.rating,
    this.poster,
    this.note,
    this.isNew = false,
  });

  final String id, type, title, year;
  final double rating;
  final String? poster, note; // note : licence ou mention courte
  final bool isNew; // pastille « Nouveau »

  factory TitleItem.fromJson(Map<String, dynamic> j) => TitleItem(
        id: j['id'],
        type: j['type'] ?? 'movie',
        title: j['title'] ?? '',
        year: j['year']?.toString() ?? '',
        rating: (j['rating'] ?? 0).toDouble(),
        poster: j['poster'],
        note: j['note'],
        isNew: j['isNew'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'title': title,
        'year': year,
        'rating': rating,
        'poster': poster,
        'note': note,
        'isNew': isNew,
      };

  String get typeLabel =>
      {'movie': 'Film', 'tv': 'Série', 'manga': 'Manga'}[type] ?? type;
}

/// Un fichier vidéo téléchargeable (source légale : licence libre / domaine public).
class MediaFile {
  const MediaFile({required this.name, required this.size, required this.url});

  final String name, url;
  final int size;

  factory MediaFile.fromJson(Map<String, dynamic> j) => MediaFile(
        name: j['name'] ?? '',
        size: (j['size'] ?? 0).toInt(),
        url: j['url'] ?? '',
      );

  String get sizeLabel {
    final mb = size / 1048576;
    return mb >= 1024
        ? '${(mb / 1024).toStringAsFixed(1)} Go'
        : '${mb.toStringAsFixed(0)} Mo';
  }
}

class TitleDetail {
  TitleDetail({
    required this.item,
    this.overview = '',
    this.genres = const [],
    this.backdrop,
    this.trailerKey,
    this.runtime,
    this.seasons,
    this.chapters,
    this.volumes,
    this.status,
    this.license = '',
    this.creator = '',
    this.files = const [],
  });

  final TitleItem item;
  final String overview;
  final List<String> genres;
  final String? backdrop, trailerKey, status;
  final int? runtime, seasons, chapters, volumes;
  final String license, creator;
  final List<MediaFile> files;

  factory TitleDetail.fromJson(Map<String, dynamic> j) => TitleDetail(
        item: TitleItem.fromJson(j),
        overview: j['overview'] ?? '',
        genres: List<String>.from(j['genres'] ?? []),
        backdrop: j['backdrop'],
        trailerKey: j['trailerKey'],
        runtime: j['runtime'],
        seasons: j['seasons'],
        chapters: j['chapters'],
        volumes: j['volumes'],
        status: j['status'],
        license: j['license'] ?? '',
        creator: j['creator'] ?? '',
        files: (j['files'] as List? ?? [])
            .map((e) => MediaFile.fromJson(e))
            .toList(),
      );
}

class HomeData {
  HomeData(this.movies, this.series, this.manga);
  final List<TitleItem> movies, series, manga;

  static List<TitleItem> _l(dynamic v) =>
      (v as List? ?? []).map((e) => TitleItem.fromJson(e)).toList();

  factory HomeData.fromJson(Map<String, dynamic> j) =>
      HomeData(_l(j['movies']), _l(j['series']), _l(j['manga']));

  Map<String, dynamic> toJson() => {
        'movies': movies.map((e) => e.toJson()).toList(),
        'series': series.map((e) => e.toJson()).toList(),
        'manga': manga.map((e) => e.toJson()).toList(),
      };
}


/// Une rangée du fil d'accueil (nouveaux films, tendances...).
class FeedSection {
  FeedSection(this.key, this.title, this.items);
  final String key, title;
  final List<TitleItem> items;

  factory FeedSection.fromJson(Map<String, dynamic> j) => FeedSection(
        j['key'] ?? '',
        j['title'] ?? '',
        (j['items'] as List? ?? []).map((e) => TitleItem.fromJson(e)).toList(),
      );

  Map<String, dynamic> toJson() => {
        'key': key,
        'title': title,
        'items': items.map((e) => e.toJson()).toList(),
      };
}

class FeedData {
  FeedData(this.sections);
  final List<FeedSection> sections;

  factory FeedData.fromJson(Map<String, dynamic> j) => FeedData(
        (j['sections'] as List? ?? []).map((e) => FeedSection.fromJson(e)).toList(),
      );

  Map<String, dynamic> toJson() => {
        'sections': sections.map((e) => e.toJson()).toList(),
      };
}


/// Un résultat de la recherche unifiée (catalogue ou source légale).
class SearchHit {
  SearchHit({
    required this.id,
    required this.kind,
    required this.title,
    this.type,
    this.year = '',
    this.poster,
    this.note = '',
    this.downloadable = false,
    this.files = const [],
    this.pages = const [],
    this.free = false,
    this.streamUrl,
    this.youtubeId,
    this.detailId,
    this.externalUrl,
  });

  final String id, kind, title, year, note;
  final String? type, poster, streamUrl, youtubeId, detailId, externalUrl;
  final bool downloadable;
  final List<MediaFile> files;
  /// URLs des planches (BD / webtoon) fournies par le catalogue partenaire.
  final List<String> pages;

  /// Contenu domaine public / Creative Commons : toujours gratuit.
  final bool free;

  bool get isComic => kind == 'comic';

  bool get isCatalog => kind == 'catalog';

  factory SearchHit.fromJson(Map<String, dynamic> j) => SearchHit(
        id: j['id'],
        kind: j['kind'] ?? 'video',
        title: j['title'] ?? '',
        type: j['type'],
        year: j['year']?.toString() ?? '',
        poster: j['poster'],
        note: j['note'] ?? '',
        downloadable: j['downloadable'] == true,
        files: (j['files'] as List? ?? []).map((e) => MediaFile.fromJson(e)).toList(),
        free: j['free'] == true,
        pages: (j['pages'] as List? ?? [])
            .map((e) => e is String ? e : (e is Map ? (e['url'] ?? '').toString() : e.toString()))
            .where((u) => u.startsWith('http'))
            .toList()
            .cast<String>(),
        streamUrl: j['streamUrl'],
        youtubeId: j['youtubeId'],
        detailId: j['detailId'],
        externalUrl: j['externalUrl'],
      );
}
