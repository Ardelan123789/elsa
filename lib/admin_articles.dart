import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'models.dart';

class AdminArticlesScreen extends StatelessWidget {
  const AdminArticlesScreen({super.key});

  Future<void> _delete(BuildContext context, String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Loeschen?'),
        content: const Text('Diesen Eintrag wirklich loeschen?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Abbrechen')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child:
                  const Text('Loeschen', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (confirm == true) {
      await FirebaseFirestore.instance.collection('articles').doc(id).delete();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F4FF),
      appBar: AppBar(
        backgroundColor: const Color(0xFF003399),
        foregroundColor: Colors.white,
        title: const Text('Artikel & Events',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF003399),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Neu'),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ArticleFormScreen()),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('articles')
            .orderBy('date', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Fehler: ${snapshot.error}'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const Center(
              child: Text('Noch keine Eintraege.',
                  style: TextStyle(color: Color(0xFF6B7A99))),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final article = Article.fromFirestore(docs[index]);
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                child: ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: article.type == 'event'
                          ? const Color(0xFF6C3CE1).withValues(alpha: 0.1)
                          : const Color(0xFF0055B8).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      article.type == 'event'
                          ? Icons.event_rounded
                          : Icons.article_rounded,
                      color: article.type == 'event'
                          ? const Color(0xFF6C3CE1)
                          : const Color(0xFF0055B8),
                    ),
                  ),
                  title: Text(article.title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    article.type == 'event' ? 'Event' : 'Artikel',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_rounded,
                            color: Color(0xFF003399)),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                ArticleFormScreen(article: article),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded,
                            color: Colors.red),
                        onPressed: () => _delete(context, article.id!),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// ============================================================
// ARTIKEL FORMULAR
// ============================================================

class ArticleFormScreen extends StatefulWidget {
  final Article? article;
  const ArticleFormScreen({super.key, this.article});

  @override
  State<ArticleFormScreen> createState() => _ArticleFormScreenState();
}

class _ArticleFormScreenState extends State<ArticleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _loading = false;

  late final TextEditingController _titleCtrl;
  late final TextEditingController _bodyCtrl;
  late final TextEditingController _summaryCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _eventURLCtrl;
  late final TextEditingController _authorCtrl;
  late final TextEditingController _authorImageURLCtrl;
  late final TextEditingController _imageURLCtrl;
  late final TextEditingController _thumbnailURLCtrl;
  late final TextEditingController _tagsCtrl;

  late String _type;
  DateTime? _date;
  DateTime? _publishedDate;

  bool get _isEdit => widget.article != null;

  @override
  void initState() {
    super.initState();
    final a = widget.article;
    _titleCtrl = TextEditingController(text: a?.title ?? '');
    _bodyCtrl = TextEditingController(text: a?.body ?? '');
    _summaryCtrl = TextEditingController(text: a?.summary ?? '');
    _locationCtrl = TextEditingController(text: a?.location ?? '');
    _eventURLCtrl = TextEditingController(text: a?.eventURL ?? '');
    _authorCtrl = TextEditingController(text: a?.author ?? '');
    _authorImageURLCtrl = TextEditingController(text: a?.authorImageURL ?? '');
    _imageURLCtrl = TextEditingController(text: a?.imageURL ?? '');
    _thumbnailURLCtrl = TextEditingController(text: a?.thumbnailURL ?? '');
    _tagsCtrl = TextEditingController(text: a?.tags.join(', ') ?? '');
    _type = a?.type ?? 'article';
    _date = a?.date;
    _publishedDate = a?.publishedDate;
  }

  @override
  void dispose() {
    for (final c in [
      _titleCtrl, _bodyCtrl, _summaryCtrl, _locationCtrl,
      _eventURLCtrl, _authorCtrl, _authorImageURLCtrl,
      _imageURLCtrl, _thumbnailURLCtrl, _tagsCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate({required bool isPublished}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: (isPublished ? _publishedDate : _date) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked == null) return;
    if (!mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
          (isPublished ? _publishedDate : _date) ?? DateTime.now()),
    );
    if (!mounted) return;
    final full = DateTime(picked.year, picked.month, picked.day,
        time?.hour ?? 0, time?.minute ?? 0);
    setState(() {
      if (isPublished) {
        _publishedDate = full;
      } else {
        _date = full;
      }
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);

    final tags = _tagsCtrl.text
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();

    final article = Article(
      id: widget.article?.id,
      title: _titleCtrl.text.trim(),
      body: _bodyCtrl.text.trim(),
      summary: _summaryCtrl.text.trim().isEmpty ? null : _summaryCtrl.text.trim(),
      date: _date,
      publishedDate: _publishedDate,
      location: _locationCtrl.text.trim().isEmpty ? null : _locationCtrl.text.trim(),
      type: _type,
      eventURL: _eventURLCtrl.text.trim().isEmpty ? null : _eventURLCtrl.text.trim(),
      author: _authorCtrl.text.trim().isEmpty ? null : _authorCtrl.text.trim(),
      authorImageURL: _authorImageURLCtrl.text.trim().isEmpty ? null : _authorImageURLCtrl.text.trim(),
      imageURL: _imageURLCtrl.text.trim().isEmpty ? null : _imageURLCtrl.text.trim(),
      thumbnailURL: _thumbnailURLCtrl.text.trim().isEmpty ? null : _thumbnailURLCtrl.text.trim(),
      tags: tags,
    );

    try {
      final col = FirebaseFirestore.instance.collection('articles');
      if (_isEdit) {
        await col.doc(article.id).update(article.toFirestore());
      } else {
        await col.add(article.toFirestore());
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Fehler: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F4FF),
      appBar: AppBar(
        backgroundColor: const Color(0xFF003399),
        foregroundColor: Colors.white,
        title: Text(_isEdit ? 'Bearbeiten' : 'Neuer Eintrag',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          TextButton(
            onPressed: _loading ? null : _save,
            child: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Text('Speichern',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _section('Typ'),
            Row(
              children: [
                Expanded(
                  child: _TypeButton(
                    label: 'Artikel',
                    icon: Icons.article_rounded,
                    selected: _type == 'article',
                    onTap: () => setState(() => _type = 'article'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _TypeButton(
                    label: 'Event',
                    icon: Icons.event_rounded,
                    selected: _type == 'event',
                    onTap: () => setState(() => _type = 'event'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _section('Pflichtfelder'),
            _field(_titleCtrl, 'Titel *', validator: _required),
            const SizedBox(height: 12),
            _field(_bodyCtrl, 'Inhalt (Body) *',
                maxLines: 6, validator: _required),
            const SizedBox(height: 20),
            _section('Optionale Felder'),
            _field(_summaryCtrl, 'Zusammenfassung', maxLines: 2),
            const SizedBox(height: 12),
            _field(_locationCtrl, 'Ort'),
            const SizedBox(height: 12),
            _field(_authorCtrl, 'Autor'),
            const SizedBox(height: 12),
            _field(_authorImageURLCtrl, 'Autor Bild-URL'),
            const SizedBox(height: 12),
            _field(_imageURLCtrl, 'Bild-URL'),
            const SizedBox(height: 12),
            _field(_thumbnailURLCtrl, 'Thumbnail-URL'),
            const SizedBox(height: 12),
            if (_type == 'event') ...[
              _field(_eventURLCtrl, 'Event-URL'),
              const SizedBox(height: 12),
            ],
            _field(_tagsCtrl, 'Tags (kommagetrennt, z.B. Wien, Recht)'),
            const SizedBox(height: 20),
            _section('Datum & Zeit'),
            _DateTile(
              label: 'Datum',
              value: _date,
              onTap: () => _pickDate(isPublished: false),
              onClear: () => setState(() => _date = null),
            ),
            const SizedBox(height: 10),
            _DateTile(
              label: 'Veroeffentlichungsdatum',
              value: _publishedDate,
              onTap: () => _pickDate(isPublished: true),
              onClear: () => setState(() => _publishedDate = null),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(title,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Color(0xFF003399),
                letterSpacing: 0.5)),
      );

  Widget _field(TextEditingController ctrl, String label,
      {int maxLines = 1, String? Function(String?)? validator}) {
    return TextFormField(
      controller: ctrl,
      maxLines: maxLines,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Pflichtfeld' : null;
}

class _TypeButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _TypeButton(
      {required this.label,
      required this.icon,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF003399) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? const Color(0xFF003399)
                : const Color(0xFFDDE3F0),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: selected ? Colors.white : const Color(0xFF6B7A99), size: 20),
            const SizedBox(width: 8),
            Text(label,
                style: TextStyle(
                    color: selected ? Colors.white : const Color(0xFF6B7A99),
                    fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

class _DateTile extends StatelessWidget {
  final String label;
  final DateTime? value;
  final VoidCallback onTap;
  final VoidCallback onClear;

  const _DateTile(
      {required this.label,
      required this.value,
      required this.onTap,
      required this.onClear});

  String _format(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}.${dt.year}  ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              const Icon(Icons.calendar_today_rounded,
                  size: 18, color: Color(0xFF003399)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: const TextStyle(
                            fontSize: 12, color: Color(0xFF6B7A99))),
                    Text(
                      value != null ? _format(value!) : 'Nicht gesetzt',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: value != null
                              ? const Color(0xFF0A1128)
                              : const Color(0xFF9BA8C0)),
                    ),
                  ],
                ),
              ),
              if (value != null)
                GestureDetector(
                  onTap: onClear,
                  child: const Icon(Icons.clear_rounded,
                      size: 18, color: Color(0xFF9BA8C0)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
