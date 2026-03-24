import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'models.dart';

class AdminSettingsScreen extends StatelessWidget {
  const AdminSettingsScreen({super.key});

  Future<void> _showLinkDialog(BuildContext context,
      {AppLink? existing, required List<AppLink> currentLinks}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final urlCtrl = TextEditingController(text: existing?.url ?? '');
    final iconCtrl = TextEditingController(text: existing?.icon ?? 'link');
    final formKey = GlobalKey<FormState>();

    // Gaengige iOS System-Icon-Namen als Vorschlaege
    const iconSuggestions = [
      'link', 'globe', 'envelope', 'phone', 'map',
      'instagram', 'person', 'star', 'info.circle',
      'calendar', 'doc', 'house', 'heart', 'bell',
    ];

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Neuer Link' : 'Link bearbeiten'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Name *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Pflichtfeld' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: urlCtrl,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'URL *',
                      hintText: 'https://...',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Pflichtfeld' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: iconCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Icon (iOS System-Name)',
                      hintText: 'z.B. link, globe, envelope',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text('Vorschlaege:',
                      style:
                          TextStyle(fontSize: 12, color: Color(0xFF6B7A99))),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: iconSuggestions.map((s) {
                      return GestureDetector(
                        onTap: () {
                          iconCtrl.text = s;
                          setDialogState(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: iconCtrl.text == s
                                ? const Color(0xFF003399)
                                : const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(s,
                              style: TextStyle(
                                  fontSize: 12,
                                  color: iconCtrl.text == s
                                      ? Colors.white
                                      : const Color(0xFF003399))),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Abbrechen')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF003399),
                  foregroundColor: Colors.white),
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;

                final newLink = AppLink(
                  name: nameCtrl.text.trim(),
                  url: urlCtrl.text.trim(),
                  icon: iconCtrl.text.trim().isEmpty
                      ? 'link'
                      : iconCtrl.text.trim(),
                );

                List<AppLink> updatedLinks;
                if (existing != null) {
                  updatedLinks = currentLinks.map((l) {
                    if (l.name == existing.name && l.url == existing.url) {
                      return newLink;
                    }
                    return l;
                  }).toList();
                } else {
                  updatedLinks = [...currentLinks, newLink];
                }

                await FirebaseFirestore.instance
                    .collection('settings')
                    .doc('links')
                    .set({
                  'links': updatedLinks.map((l) => l.toMap()).toList()
                });

                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(existing == null ? 'Hinzufuegen' : 'Speichern'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteLink(
      BuildContext context, AppLink link, List<AppLink> currentLinks) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Link loeschen?'),
        content: Text('"${link.name}" wirklich loeschen?'),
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
    if (confirm != true) return;

    final updatedLinks =
        currentLinks.where((l) => !(l.name == link.name && l.url == link.url)).toList();

    await FirebaseFirestore.instance
        .collection('settings')
        .doc('links')
        .set({'links': updatedLinks.map((l) => l.toMap()).toList()});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F4FF),
      appBar: AppBar(
        backgroundColor: const Color(0xFF003399),
        foregroundColor: Colors.white,
        title: const Text('Links & Einstellungen',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('settings')
            .doc('links')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Fehler: ${snapshot.error}'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snapshot.data?.data() as Map<String, dynamic>?;
          final rawLinks = data?['links'] as List<dynamic>? ?? [];
          final links = rawLinks
              .map((l) => AppLink.fromMap(l as Map<String, dynamic>))
              .toList();

          return Column(
            children: [
              Expanded(
                child: links.isEmpty
                    ? const Center(
                        child: Text('Noch keine Links.',
                            style: TextStyle(color: Color(0xFF6B7A99))),
                      )
                    : ReorderableListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: links.length,
                        onReorder: (oldIndex, newIndex) async {
                          if (newIndex > oldIndex) newIndex--;
                          final reordered = [...links];
                          final item = reordered.removeAt(oldIndex);
                          reordered.insert(newIndex, item);
                          await FirebaseFirestore.instance
                              .collection('settings')
                              .doc('links')
                              .set({
                            'links':
                                reordered.map((l) => l.toMap()).toList()
                          });
                        },
                        itemBuilder: (context, index) {
                          final link = links[index];
                          return Card(
                            key: ValueKey('${link.name}_$index'),
                            margin: const EdgeInsets.only(bottom: 10),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                            child: ListTile(
                              leading: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0055B8)
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(Icons.link_rounded,
                                    color: Color(0xFF0055B8)),
                              ),
                              title: Text(link.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(link.url,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12)),
                                  Container(
                                    margin: const EdgeInsets.only(top: 4),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEEF2FF),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'Icon: ${link.icon}',
                                      style: const TextStyle(
                                          fontSize: 11,
                                          fontFamily: 'monospace',
                                          color: Color(0xFF003399)),
                                    ),
                                  ),
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.edit_rounded,
                                        color: Color(0xFF003399)),
                                    onPressed: () => _showLinkDialog(context,
                                        existing: link,
                                        currentLinks: links),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        color: Colors.red),
                                    onPressed: () =>
                                        _deleteLink(context, link, links),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF003399),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Neuer Link',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold)),
                    onPressed: () =>
                        _showLinkDialog(context, currentLinks: links),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
