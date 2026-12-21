import 'package:decimal/decimal.dart';

import '../../../core/pricing/pricing.dart';

class Book {
  const Book({
    required this.id,
    required this.title,
    required this.authors,
    required this.pricing,
    this.subtitle,
    this.description,
    this.isbn13,
    this.publisher,
    this.publicationYear,
    this.pages,
    this.language = 'English',
    this.coverUrl,
    this.dominantColor,
    this.categories = const [],
    this.categorySlugs = const [],
    this.hardAvailable = true,
    this.pdfAvailable = true,
    this.pdfRights,
    this.stock = 0,
    this.rating = 0,
    this.reviewCount = 0,
    this.hasSample = false,
    this.isDemo = false,
    this.isFeatured = false,
    this.aiSummaryAllowed = false,
    this.freeRead = false,
    this.hasEpub = false,
    this.priceSource,
    this.popularity = 0,
    this.createdAt = '',
  });

  final String id;
  final String title;
  final String? subtitle;
  final String? description;
  final List<String> authors;
  final String? isbn13;
  final String? publisher;
  final int? publicationYear;
  final int? pages;
  final String language;
  final String? coverUrl;
  final String? dominantColor;
  final List<String> categories;
  final List<String> categorySlugs;
  final BookPricing pricing;
  final bool hardAvailable;
  final bool pdfAvailable;
  final String? pdfRights;
  final int stock;
  final double rating;
  final int reviewCount;
  final bool hasSample;
  final bool isDemo;
  final bool isFeatured;
  final bool aiSummaryAllowed;
  /// The edition grants complete free online reading (server re-checks on every page).
  final bool freeRead;
  /// The digital edition also has an EPUB (same purchase as the PDF).
  final bool hasEpub;
  final String? priceSource;
  final int popularity;
  final String createdAt;

  String get authorLine => authors.isEmpty ? 'Unknown author' : authors.join(', ');
  bool get inStock => hardAvailable && stock > 0;
  bool get lowStock => inStock && stock <= 5;
  bool get isDemoPrice => pricing.status == PriceStatus.demo;
  FormatPrice get hard => pricing.hard;
  FormatPrice get pdf => pricing.pdf;

  /// Best (largest) discount badge across formats – identical by design.
  int get discountPercent => pricing.hard.discountPercentRounded;

  static List<String> _list(Object? v) => v is List ? v.map((e) => e.toString()).toList() : const [];

  factory Book.fromJson(Map<String, dynamic> j) {
    final status = PriceStatus.parse(j['price_status'] as String?);
    return Book(
      id: j['id'] as String,
      title: j['title'] as String,
      subtitle: j['subtitle'] as String?,
      description: j['description'] as String?,
      authors: _list(j['authors']),
      isbn13: j['isbn13'] as String?,
      publisher: j['publisher'] as String?,
      publicationYear: j['publication_year'] as int?,
      pages: j['pages'] as int?,
      language: (j['language'] as String?) ?? 'English',
      coverUrl: j['cover_url'] as String?,
      dominantColor: j['dominant_color'] as String?,
      categories: _list(j['categories']),
      categorySlugs: _list(j['category_slugs']),
      pricing: BookPricing(
        hardSelling: dec(j['hard_selling_price']),
        hardOriginal: j['hard_original_price'] == null ? null : dec(j['hard_original_price']),
        status: status,
        pdfReferenceConfirmed: (j['pdf_reference_confirmed'] as bool?) ?? j['pdf_original_price'] != null,
      ),
      hardAvailable: (j['hard_available'] as bool?) ?? true,
      pdfAvailable: (j['pdf_available'] as bool?) ?? false,
      pdfRights: j['pdf_rights'] as String?,
      stock: (j['stock'] as num?)?.toInt() ?? 0,
      rating: (j['rating'] as num?)?.toDouble() ?? 0,
      reviewCount: (j['review_count'] as num?)?.toInt() ?? 0,
      hasSample: (j['has_sample'] as bool?) ?? false,
      isDemo: (j['is_demo'] as bool?) ?? false,
      isFeatured: (j['is_featured'] as bool?) ?? false,
      aiSummaryAllowed: (j['ai_summary_allowed'] as bool?) ?? false,
      freeRead: (j['rights'] as Map?)?['free_full_read'] == true,
      hasEpub: j['epub_path'] != null,
      priceSource: j['original_price_source'] as String?,
      popularity: (j['popularity'] as num?)?.toInt() ?? 0,
      createdAt: (j['created_at'] as String?) ?? '',
    );
  }

  /// Demo instance used by previews and widget tests.
  static Book sample({String id = 'demo', String title = 'Clean Code', int original = 15000, int selling = 3000}) => Book(
    id: id,
    title: title,
    authors: const ['Robert C. Martin'],
    pricing: BookPricing(hardSelling: Decimal.fromInt(selling), hardOriginal: Decimal.fromInt(original), status: PriceStatus.demo, pdfReferenceConfirmed: true),
    stock: 12,
    rating: 4.6,
    reviewCount: 128,
    categories: const ['Programming'],
    isDemo: true,
  );
}

/// A home-page section: a field (Programming, Electrical…), a story genre
/// (Horror, Mystery…) or a famous author (Shakespeare, Marlowe…).
class Category {
  const Category({
    required this.id,
    required this.name,
    required this.slug,
    this.icon,
    this.colorHex,
    this.kind = 'field',
    this.coverUrl,
    this.coverTitle,
    this.bookCount = 0,
    this.coverUrls = const [],
    this.tagline,
  });
  final String id;
  final String name;
  final String slug;
  final String? icon;
  final String? colorHex;
  final String kind; // field | genre | author
  final String? coverUrl;
  final String? coverTitle;
  final int bookCount;
  final List<String> coverUrls;
  final String? tagline;

  factory Category.fromJson(Map<String, dynamic> j) => Category(
        id: j['id'] as String,
        name: j['name'] as String,
        slug: j['slug'] as String,
        icon: j['icon'] as String?,
        colorHex: j['color_hex'] as String?,
        kind: (j['kind'] as String?) ?? 'field',
        coverUrl: j['cover_url'] as String?,
        coverTitle: j['cover_title'] as String?,
        bookCount: (j['book_count'] as num?)?.toInt() ?? 0,
        coverUrls: ((j['cover_urls'] as List?) ?? const []).cast<String>(),
        tagline: j['tagline'] as String?,
      );
}

class Banner {
  const Banner({required this.id, required this.title, this.subtitle, this.ctaLabel, this.ctaRoute, this.gradient = const []});
  final String id;
  final String title;
  final String? subtitle;
  final String? ctaLabel;
  final String? ctaRoute;
  final List<String> gradient;

  factory Banner.fromJson(Map<String, dynamic> j) => Banner(
    id: j['id'] as String,
    title: j['title'] as String,
    subtitle: j['subtitle'] as String?,
    ctaLabel: j['cta_label'] as String?,
    ctaRoute: j['cta_route'] as String?,
    gradient: (j['gradient'] as List?)?.cast<String>() ?? const [],
  );
}

class Review {
  const Review({
    required this.id,
    required this.userId,
    required this.rating,
    required this.createdAt,
    this.title,
    this.body,
    this.authorName,
    this.verified = false,
    this.likes = 0,
    this.likedByMe = false,
    this.isDemo = false,
  });
  final String id;
  final String userId;
  final int rating;
  final String? title;
  final String? body;
  final String? authorName;
  final bool verified;
  final int likes;
  final bool likedByMe;
  final bool isDemo;
  final DateTime createdAt;

  factory Review.fromJson(Map<String, dynamic> j, {String? me}) => Review(
    id: j['id'] as String,
    userId: j['user_id'] as String,
    rating: (j['rating'] as num).toInt(),
    title: j['title'] as String?,
    body: j['body'] as String?,
    authorName: j['author_name'] as String?,
    verified: (j['is_verified_purchase'] as bool?) ?? false,
    likes: (j['likes_count'] as num?)?.toInt() ?? 0,
    likedByMe: me != null && ((j['review_likes'] as List?) ?? const []).any((l) => l['user_id'] == me),
    isDemo: (j['is_demo'] as bool?) ?? false,
    createdAt: DateTime.parse(j['created_at'] as String),
  );
}
