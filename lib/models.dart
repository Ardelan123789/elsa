import 'package:cloud_firestore/cloud_firestore.dart';

// ============================================================
// ALBUM
// ============================================================

class AlbumItem {
  final String? id;
  final String imageURL;
  final DateTime? date;
  final String? caption;

  AlbumItem({this.id, required this.imageURL, this.date, this.caption});

  Map<String, dynamic> toFirestore() => {
        'imageURL': imageURL,
        'date': date != null ? Timestamp.fromDate(date!) : null,
        'caption': caption,
      };

  factory AlbumItem.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    return AlbumItem(
      id: doc.id,
      imageURL: d['imageURL'] ?? '',
      date: (d['date'] as Timestamp?)?.toDate(),
      caption: d['caption'],
    );
  }
}

// ============================================================
// ARTICLE
// ============================================================

class Article {
  final String? id;
  final String title;
  final String body;
  final String? summary;
  final DateTime? date;
  final DateTime? publishedDate;
  final String? location;
  final String type; // 'event' oder 'article'
  final String? eventURL;
  final String? author;
  final String? authorImageURL;
  final String? imageURL;
  final String? thumbnailURL;
  final List<String> tags;

  Article({
    this.id,
    required this.title,
    required this.body,
    this.summary,
    this.date,
    this.publishedDate,
    this.location,
    this.type = 'article',
    this.eventURL,
    this.author,
    this.authorImageURL,
    this.imageURL,
    this.thumbnailURL,
    this.tags = const [],
  });

  Map<String, dynamic> toFirestore() => {
        'title': title,
        'body': body,
        'summary': summary,
        'date': date != null ? Timestamp.fromDate(date!) : null,
        'publishedDate':
            publishedDate != null ? Timestamp.fromDate(publishedDate!) : null,
        'location': location,
        'type': type,
        'eventURL': eventURL,
        'author': author,
        'authorImageURL': authorImageURL,
        'imageURL': imageURL,
        'thumbnailURL': thumbnailURL,
        'tags': tags,
      };

  factory Article.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    return Article(
      id: doc.id,
      title: d['title'] ?? '',
      body: d['body'] ?? '',
      summary: d['summary'],
      date: (d['date'] as Timestamp?)?.toDate(),
      publishedDate: (d['publishedDate'] as Timestamp?)?.toDate(),
      location: d['location'],
      type: d['type'] ?? 'article',
      eventURL: d['eventURL'],
      author: d['author'],
      authorImageURL: d['authorImageURL'],
      imageURL: d['imageURL'],
      thumbnailURL: d['thumbnailURL'],
      tags: List<String>.from(d['tags'] ?? []),
    );
  }
}

// ============================================================
// TAG
// ============================================================

class Tag {
  final String? id;
  final String name;
  final String? color; // Hex z.B. "#FF5733"

  Tag({this.id, required this.name, this.color});

  Map<String, dynamic> toFirestore() => {
        'name': name,
        'color': color,
      };

  factory Tag.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    return Tag(id: doc.id, name: d['name'] ?? '', color: d['color']);
  }
}

// ============================================================
// SETTINGS / LINK
// ============================================================

class AppLink {
  final String icon; // iOS System-Name z.B. "link", "globe"
  final String name;
  final String url;

  AppLink({required this.icon, required this.name, required this.url});

  Map<String, dynamic> toMap() => {'icon': icon, 'name': name, 'url': url};

  factory AppLink.fromMap(Map<String, dynamic> m) => AppLink(
        icon: m['icon'] ?? '',
        name: m['name'] ?? '',
        url: m['url'] ?? '',
      );
}
