# Checks for the next app release — MIDTRANS in Latin letters (owner, 2026-12-10)

The source now writes MIDTRANS instead of «ميدترانس» everywhere (app texts, Android app name, store listings, privacy draft).
On the next build, confirm each point on a real build before submitting:

1. Android launcher name (Arabic phone): «… · MIDTRANS», not cut off on the home screen.
2. About screen and app header line: «MIDTRANS», no leftover «ميدترانس».
3. Arabic sentences that contain MIDTRANS read right-to-left correctly (no jumping words or punctuation):
   footer notice, «لم تجد بندك؟», request-quote button, MIRA welcome, contact-intro, reply messages, rates and notifications prompts.
4. MIRA: typing «فريق ميدترانس» or «فريق MIDTRANS» still opens the talk-to-the-team form.
5. App Store (ar-SA and en-US) and Google Play / AppGallery: paste the updated texts from store/listing.md and
   store/appstore/listing-apple.json; the Arabic keyword field now has MIDTRANS (92 of 100 chars).
6. Privacy policy text in the stores matches /…-app/privacy.html on mid-trans.com (already MIDTRANS there).
7. flutter analyze clean and flutter test green (on 2026-12-10: 50/50 Syrian, 51/51 GCC).
