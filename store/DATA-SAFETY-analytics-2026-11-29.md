# إفصاحات البيانات بعد إضافة Firebase Analytics (التطبيقان) — 2026-11-29

**ماذا تغيّر:** إضافة Firebase Analytics لقياس مسار «اشحن هذه البضاعة». القائمة الكاملة للأحداث:
- `tariff_search`: عدد النتائج.
- `item_view`: الفصل (رقمان).
- `ship_tap`: من أين ضُغط الزر.
- `ship_form_submit`: الطريقة وبلد الشحن، وهل المستخدم مسجّل.
- `ship_request_ok` و`ship_request_fail`: الطريقة أو سبب الفشل.
- `whatsapp_tap`.

**ما لا يُرسل:** لا اسم ولا بريد ولا هاتف ولا نص طلب. لا معرّف إعلاني، ولا تخصيص إعلانات (معطّل في AndroidManifest.xml وInfo.plist).

**متى:** يجب تحديث الإفصاحات من حساب المالك قبل نشر أول إصدار يحتوي هذا التغيير (الفرع `feat/ship-request`). لا تغيير مطلوب قبل ذلك.

## Google Play › App content › Data safety

| نوع البيانات | يُجمع؟ | يُشارك؟ | الغرض | اختياري؟ |
|---|---|---|---|---|
| App activity › App interactions | نعم | لا | Analytics | لا |
| Device or other IDs (معرّف نسخة Firebase) | نعم | لا | Analytics | لا |

- البيانات مشفّرة أثناء النقل: نعم.
- يمكن طلب حذف البيانات: نعم (حذف الحساب من التطبيق، أو مراسلة info@mid-trans.com).
- Ads › «Does your app contain ads?»: **No** (قرار المالك 2026-11-29).

## App Store Connect › App Privacy

| الفئة | النوع | مربوط بهوية المستخدم؟ | تتبّع؟ | الغرض |
|---|---|---|---|---|
| Usage Data | Product Interaction | لا | لا | Analytics |
| Identifiers | Device ID | لا | لا | Analytics |

## Huawei AppGallery

- النسخة الخاصة بـAppGallery تحتوي Firebase أيضاً. يُحدَّث «Privacy statement / data collection» بالمعلومات نفسها.

## سياسة الخصوصية

- تُضاف فقرة قصيرة إلى https://www.mid-trans.com/privacy-policy/ (عبر جلسة الموقع، لا من جلسة التطبيقات): «تستخدم تطبيقات التعرفة Firebase Analytics لإحصاءات استخدام مجهولة، بلا معرّف إعلاني».
