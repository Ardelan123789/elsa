import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'admin_articles.dart';
import 'admin_album.dart';
import 'admin_tags.dart';
import 'admin_settings.dart';

class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFF0F4FF),
      appBar: AppBar(
        backgroundColor: const Color(0xFF003399),
        foregroundColor: Colors.white,
        title: const Text('Admin Dashboard',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Abmelden',
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Abmelden?'),
                  content: const Text('Moechtest du dich wirklich abmelden?'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Abbrechen')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Abmelden',
                            style: TextStyle(color: Colors.red))),
                  ],
                ),
              );
              if (confirm == true) {
                await FirebaseAuth.instance.signOut();
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (user != null)
              Container(
                margin: const EdgeInsets.only(bottom: 24),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF003399), Color(0xFF0055CC)],
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.person_rounded,
                          color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Angemeldet als',
                              style: TextStyle(
                                  color: Colors.white70, fontSize: 12)),
                          Text(user.email ?? '',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            _AdminCard(
              icon: Icons.article_rounded,
              title: 'Artikel & Events',
              subtitle: 'Erstellen, bearbeiten, loeschen',
              color: const Color(0xFF6C3CE1),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const AdminArticlesScreen())),
            ),
            const SizedBox(height: 14),
            _AdminCard(
              icon: Icons.photo_library_rounded,
              title: 'Album',
              subtitle: 'Fotos hochladen und verwalten',
              color: const Color(0xFF00A896),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const AdminAlbumScreen())),
            ),
            const SizedBox(height: 14),
            _AdminCard(
              icon: Icons.label_rounded,
              title: 'Tags',
              subtitle: 'Tags erstellen und Farben festlegen',
              color: const Color(0xFFE65100),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const AdminTagsScreen())),
            ),
            const SizedBox(height: 14),
            _AdminCard(
              icon: Icons.link_rounded,
              title: 'Links & Einstellungen',
              subtitle: 'App-Links hinzufuegen und verwalten',
              color: const Color(0xFF0055B8),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const AdminSettingsScreen())),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _AdminCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 2,
      shadowColor: color.withValues(alpha: 0.2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0A1128))),
                    const SizedBox(height: 3),
                    Text(subtitle,
                        style: const TextStyle(
                            fontSize: 13, color: Color(0xFF6B7A99))),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  color: color.withValues(alpha: 0.6)),
            ],
          ),
        ),
      ),
    );
  }
}
