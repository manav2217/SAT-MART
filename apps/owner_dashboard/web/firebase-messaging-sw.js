// Background web push for the SAT MART dashboard (Firebase Cloud Messaging).
// Shows "New order" notifications even when the dashboard tab is closed.
// Config comes from firebase-config.js, generated from config/env.json by
// tool/gen_firebase_web_config.py. Without it this worker does nothing.
importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-messaging-compat.js');

try {
  importScripts('firebase-config.js'); // defines self.SATMART_FIREBASE_CONFIG
} catch (e) {
  // Not configured yet.
}

if (self.SATMART_FIREBASE_CONFIG && self.SATMART_FIREBASE_CONFIG.apiKey) {
  firebase.initializeApp(self.SATMART_FIREBASE_CONFIG);
  // Messages with a "notification" part are displayed by Firebase automatically.
  firebase.messaging();
}

// Clicking a notification opens (or focuses) the dashboard.
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil((async () => {
    const all = await clients.matchAll({ type: 'window', includeUncontrolled: true });
    const here = all.find((c) => c.url.startsWith(self.registration.scope.replace(/firebase-cloud-messaging-push-scope\/?$/, '')));
    if (here) return here.focus();
    return clients.openWindow('./');
  })());
});
