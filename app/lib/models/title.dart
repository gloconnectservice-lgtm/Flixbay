class TitleItem {
  const TitleItem({
    required this.id,
    required this.type,
    required this.title,
    required this.year,
    required this.rating,
    this.poster,
  });

  final String id, type, title, year;
  final double rating;
  final String? poster;

  factory TitleItem.fromJson(Map<String, dynamic> j) => TitleItem(
        id: j['id'],
        type: j['type'] ?? 'movie',
        title: j['title'] ?? '',
        year: j['year']?.toString() ?? '',
        rating: (j['rating'] ?? 0).toDouble(),
        poster: j['poster'],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'title': title,
        'year': year,
        'rating': rating,
        'poster': poster,
      };

  String get typeLabel =>
      {'movie': 'Film', 'tv': 'Série', 'manga': 'Manga'}[type] ?? type;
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
  });

  final TitleItem item;
  final String overview;
  final List<String> genres;
  final String? backdrop, trailerKey, status;
  final int? runtime, seasons, chapters, volumes;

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
