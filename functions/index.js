const { onSchedule } = require("firebase-functions/v2/scheduler");
const { logger } = require("firebase-functions");
const admin = require("firebase-admin");
const axios = require("axios");

admin.initializeApp();
const db = admin.firestore();

// ─── Konfiguration ───────────────────────────────────────────

const LINKTREE_URL = "https://linktr.ee/elsa.vienna";

const EXCLUDE_KEYWORDS = [
  "alumni", "mitglied", "whatsapp", "homepage",
  "website", "instagram", "facebook", "ordentliches", "join us",
];

// ─── Hilfsfunktionen ─────────────────────────────────────────

function detectCategory(title) {
  const t = title.toLowerCase();
  for (const kw of EXCLUDE_KEYWORDS) {
    if (t.includes(kw)) return null; // ausschließen
  }
  if (t.includes("moot") || t.includes("mun") || t.includes("competition")) {
    return "Moot Court";
  }
  if (t.includes("praktik") || t.includes("traineeship") || t.includes("internship")) {
    return "Praktikum";
  }
  return "Meet & Greet";
}

function detectLocation(title) {
  const t = title.toLowerCase();
  if (t.includes("porto") || t.includes("portugal")) return "Porto, Portugal";
  if (t.includes("brussels") || t.includes("brüssel")) return "Brussels, Belgium";
  if (t.includes("strasbourg")) return "Strasbourg, France";
  if (t.includes("online")) return "Online";
  return "Wien";
}

async function fetchLinktreeEvents() {
  const response = await axios.get(LINKTREE_URL, {
    headers: { "User-Agent": "Mozilla/5.0 (compatible; ElsaEventsBot/1.0)" },
    timeout: 15000,
  });

  // Linktree bettet alle Daten als __NEXT_DATA__ JSON in die HTML ein
  const match = response.data.match(
    /<script id="__NEXT_DATA__" type="application\/json">([\s\S]*?)<\/script>/
  );
  if (!match) {
    logger.warn("__NEXT_DATA__ nicht gefunden – Linktree hat möglicherweise die Struktur geändert.");
    return [];
  }

  const data = JSON.parse(match[1]);
  const links =
    data?.props?.pageProps?.account?.links ??
    data?.props?.pageProps?.links ??
    [];

  const events = [];
  for (const link of links) {
    const title = link.title?.trim() ?? "";
    const url = link.url?.trim() ?? "";
    if (!title || !url) continue;

    const category = detectCategory(title);
    if (!category) continue; // ausgefiltert

    events.push({
      title,
      url,
      category,
      location: detectLocation(title),
    });
  }

  return events;
}

// ─── Cloud Function: Stündlicher Check ───────────────────────

exports.checkForNewElsaEvents = onSchedule(
  {
    schedule: "every 1 hours",
    timeZone: "Europe/Vienna",
    region: "europe-west1",
  },
  async () => {
    logger.info("Starte Linktree-Check...");

    let events;
    try {
      events = await fetchLinktreeEvents();
    } catch (err) {
      logger.error("Fehler beim Abrufen von Linktree:", err.message);
      return;
    }

    if (events.length === 0) {
      logger.info("Keine Events auf Linktree gefunden.");
      return;
    }

    // Bekannte Events aus Firestore laden
    const knownRef = db.collection("known_elsa_events");
    const knownSnapshot = await knownRef.get();
    const knownUrls = new Set(knownSnapshot.docs.map((doc) => doc.data().url));

    // Neue Events herausfiltern
    const newEvents = events.filter((e) => !knownUrls.has(e.url));

    if (newEvents.length === 0) {
      logger.info("Keine neuen Events gefunden.");
      return;
    }

    logger.info(`${newEvents.length} neue Event(s) gefunden!`);

    // Neue Events in Firestore speichern
    const batch = db.batch();
    for (const event of newEvents) {
      const docId = Buffer.from(event.url).toString("base64").replace(/[/=]/g, "_");
      batch.set(knownRef.doc(docId), {
        ...event,
        addedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();

    // Push-Benachrichtigung für jedes neue Event senden
    for (const event of newEvents) {
      try {
        await admin.messaging().send({
          topic: "elsa_events", // Alle App-Nutzer die subscribed sind
          notification: {
            title: "🎉 Neues ELSA Event!",
            body: event.title,
          },
          data: {
            category: event.category,
            url: event.url,
            location: event.location,
          },
          android: {
            priority: "high",
            notification: {
              channelId: "elsa_events_channel",
              sound: "default",
            },
          },
          apns: {
            payload: {
              aps: {
                sound: "default",
                badge: 1,
              },
            },
          },
        });
        logger.info(`✓ Push gesendet: "${event.title}"`);
      } catch (err) {
        logger.error(`Fehler beim Senden der Push-Benachrichtigung für "${event.title}":`, err);
      }
    }
  }
);
