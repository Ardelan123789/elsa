import 'package:flutter/material.dart';

void main() {
  runApp(const ElsaEventsApp());
}

class ElsaEventsApp extends StatelessWidget {
  const ElsaEventsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(scaffoldBackgroundColor: const Color(0xFFF5F7F9)), // Hellgrauer Hintergrund wie im Screenshot
      home: const DashboardPage(),
    );
  }
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 1. Scaffold: Das Grundgerüst mit App-Leiste
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          "ELSA Events",
          style: TextStyle(color: Color(0xFF003399), fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(onPressed: () {}, icon: const Icon(Icons.notifications_active, color: Color(0xFF003399)))
        ],
      ),
      body: Column(
        // 2. Column: Ordnet Header, Filter und Liste untereinander an
        children: [
          // --- HEADER: Die 3 Info-Boxen (Row) ---
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                _buildInfoBox("Anmeldungen", "0", "Aktiv"),
                const SizedBox(width: 8),
                _buildInfoBox("Verfügbare Events", "13", "Neu"),
                const SizedBox(width: 8),
                _buildInfoBox("Push Status", "An", "On"),
              ],
            ),
          ),

          // --- FILTER LEISTE (Optional, aber im Screenshot zu sehen) ---
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: ["Alle", "Moot Courts", "Meet & Greets", "Praktika"]
                  .map((label) => Padding(
                        padding: const EdgeInsets.only(right: 8.0),
                        child: ChoiceChip(label: Text(label), selected: label == "Alle"),
                      ))
                  .toList(),
            ),
          ),

          const SizedBox(height: 10),

          // 3. ListView: Der scrollbare Bereich für die Karten
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildEventCard(
                  category: "Moot Court",
                  title: "ELSA Moot Court Competition on WTO Law",
                  location: "Brussels, Belgium",
                  date: "25. März 2026",
                ),
                _buildEventCard(
                  category: "Praktikum",
                  title: "ELSA Traineeship at European Parliament",
                  location: "Brussels/Strasbourg",
                  date: "15. März 2026",
                ),
                // Hier kannst du beliebig viele Karten hinzufügen
              ],
            ),
          ),
        ],
      ),
    );
  }

  // HILFS-WIDGET: Die Info-Boxen oben
  Widget _buildInfoBox(String title, String value, String badge) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.black12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 10, color: Colors.grey)),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  // HILFS-WIDGET: Eine einzelne Event-Karte
  Widget _buildEventCard({required String category, required String title, required String location, required String date}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: const Color(0xFF003399), borderRadius: BorderRadius.circular(5)),
              child: Text(category, style: const TextStyle(color: Colors.white, fontSize: 10)),
            ),
            const SizedBox(height: 10),
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Row(children: [const Icon(Icons.location_on, size: 16, color: Colors.grey), Text(" $location")]),
            Row(children: [const Icon(Icons.calendar_today, size: 16, color: Colors.grey), Text(" $date")]),
            const SizedBox(height: 15),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {},
                style: ElevatedButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white),
                child: const Text("Jetzt anmelden"),
              ),
            )
          ],
        ),
      ),
    );
  }
}