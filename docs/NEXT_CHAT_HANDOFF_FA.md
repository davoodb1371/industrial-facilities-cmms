# یادداشت ماندگار ادامه کار دابریا — برای شروع چت بعدی

**آخرین به‌روزرسانی:** ۱۷ دسامبر ۲۰۲۶  
**مخزن قطعی:** https://github.com/davoodb1371/industrial-facilities-cmms  
**نام محصول:** DABERIA | دابریا  
**پلتفرم‌ها:** Android و Windows

## وضعیت دقیق GitHub در زمان ثبت این یادداشت

- شاخه پیش‌فرض `main` هنوز commit پوسته اولیه `980d4286c6a243151953daee73d00711bf0e717d` را دارد؛ آن را به‌عنوان نسخه محصول کامل در نظر نگیر.
- PR شماره ۷ با عنوان `Smart equipment onboarding, clearer execution reports, and Windows 401 fix` باز است و شاخه آن `fix/windows-demo-auth-session-401` است.
- commit سر PR7 در زمان شروع این کار: `457b8709033f1f00dab32d20ae83eb3e2fc51f1f`.
- PR7 بر پایه `feature/engineering-command-center-ai` قرار دارد و هنوز Merge نشده است.
- PR شماره ۸ با عنوان `security: harden production auth and anchor DABERIA P0-P3 execution` باز و به‌صورت Draft است؛ base آن شاخه PR7 یعنی `fix/windows-demo-auth-session-401` است. این PR به `main` هدف‌گیری نشده است.
- چهار issue پایدار برای ادامه کار ساخته شده‌اند: [P0 OIDC #9](https://github.com/davoodb1371/industrial-facilities-cmms/issues/9)، [P1 Offline Outbox #10](https://github.com/davoodb1371/industrial-facilities-cmms/issues/10)، [P2 QR و PM چندمحرکی #11](https://github.com/davoodb1371/industrial-facilities-cmms/issues/11)، [P3 انبار/ایمنی/قابلیت اطمینان #12](https://github.com/davoodb1371/industrial-facilities-cmms/issues/12).
- PR6 هم باز است، اما رویکرد احراز هویت آن با PR7 متفاوت است؛ این دو را کورکورانه با هم ادغام نکن.
- برای کار فعلی شاخه مستقل `feat/roadmap-p0-p3-foundation-2026-12-17` از سر PR7 ساخته شده است.
- کار جدید باید روی همین شاخه/PR وابسته ادامه یابد، نه روی `main`.

## کار انجام‌شده در این مرحله

- [x] بررسی مجدد دسترسی GitHub، PRها، شاخه و commit مرجع.
- [x] شاخه مستقل P0–P3 ساخته شد.
- [x] اعتبارسنجی startup برای Production/Staging اضافه شد: نبودن OIDC Authority HTTPS یا Audience باید باعث توقف startup شود.
- [x] زمان‌بند PM قابل غیرفعال‌سازی از config شد؛ تست‌های یکپارچه آن را خاموش می‌کنند تا قبل از Migration دیتابیس تست اجرا نشود.
- [x] تست‌های واحد برای اعتبارسنجی Authority و Audience اضافه شد.
- [x] سند اولویت‌های P0 تا P3 در `docs/DEVELOPMENT_PRIORITY_P0_P3_FA.md` ایجاد شد.
- [x] همین یادداشت ادامه‌کار در `docs/NEXT_CHAT_HANDOFF_FA.md` ایجاد شد.
- [ ] نتیجه CI شاخه جدید هنوز باید خوانده و تأیید شود.
- [x] PR شماره ۸ به‌صورت Draft و روی شاخه PR7 باز شد.
- [ ] Product CI آخرین commit باید سبز شود؛ سپس PR از Draft خارج و diff بازبینی شود. تا آن زمان merge نکن.

## مرزهای مهم — چه چیزی هنوز کامل نشده است؟

- سرور OIDC داخلی با ASP.NET Core Identity + OpenIddict، PKCE S256، refresh rotation/reuse detection، logout/revoke و دعوت کاربر هنوز کامل نشده است. کد جدید فقط پیکربندی تولید را fail-fast امن می‌کند.
- P1: Offline read-only cache موجود است؛ Offline write outbox و sync مطمئن هنوز پیاده‌سازی نشده است.
- P2: QR تولیدی در کلاینت وجود دارد، اما اسکن end-to-end و PM meter/condition/event چندمحرکی کامل نیست.
- P3: inventory/BOM/transactions، Permit-to-Work/LOTO/JSA و داده خام کامل قابلیت اطمینان هنوز پیاده‌سازی نشده‌اند.
- APK فعلی Debug است؛ Release امضاشده و تست روی گوشی واقعی هنوز اثبات نشده‌اند.
- Windows build موفق قبلی اثبات اجرای برنامه روی رایانه مشتری نیست. بسته Windows قبلی به PostgreSQL portable جداگانه نیاز دارد.

## ترتیب ادامه کار

1. همین شاخه را fetch کن؛ diff و CI آخرین commit را بررسی کن.
2. در صورت سبز بودن CI، PR آن را به شاخه `fix/windows-demo-auth-session-401` باز کن (PR وابسته به PR7).
3. P0 را کامل کن: OpenIddict + ASP.NET Core Identity + PKCE برای Android/Windows، refresh rotation/replay detection، tenant selection، logout/revoke و تست‌های end-to-end.
4. سپس P1: API idempotency + local outbox پایدار + conflict resolution + تست آفلاین واقعی.
5. سپس P2: QR scan + meter readings + multi-trigger PM و جلوگیری از صدور تکراری.
6. سپس P3: inventory/BOM، PTW/LOTO/JSA و مدل failure/downtime برای KPI معتبر.
7. در پایان هر برش، docs و همین handoff را با commit/CI جدید به‌روز کن.

## متن آماده برای راهنمایی در چت بعدی

این متن را در چت جدید کپی کن:

> ادامه توسعه پروژه DABERIA را از مخزن قطعی https://github.com/davoodb1371/industrial-facilities-cmms انجام بده. ابتدا فایل‌های docs/NEXT_CHAT_HANDOFF_FA.md و docs/DEVELOPMENT_PRIORITY_P0_P3_FA.md را بخوان و وضعیت واقعی شاخه‌ها، PRها و آخرین CI را دوباره از GitHub بررسی کن. کار روی شاخه feat/roadmap-p0-p3-foundation-2026-12-17 و زنجیره وابسته به PR7 است؛ main هنوز محصول کامل نیست. P0 تا P3 را به ترتیب و به‌صورت کد واقعی، API، دیتابیس، UI، تست و CI اجرا کن. کارهای انجام‌شده را دوباره انجام نده، قابلیت ناتمام را تکمیل‌شده ادعا نکن، PRها را کورکورانه merge نکن و قبل از هر ادغام به main منتظر تأیید صریح من بمان. پس از هر برش، نتیجه تست و commit را در همین یادداشت ثبت کن.

## لینک‌های مرجع

- مخزن: https://github.com/davoodb1371/industrial-facilities-cmms
- PR7: https://github.com/davoodb1371/industrial-facilities-cmms/pull/7
- PR8: https://github.com/davoodb1371/industrial-facilities-cmms/pull/8
- Issue P0: https://github.com/davoodb1371/industrial-facilities-cmms/issues/9
- Issue P1: https://github.com/davoodb1371/industrial-facilities-cmms/issues/10
- Issue P2: https://github.com/davoodb1371/industrial-facilities-cmms/issues/11
- Issue P3: https://github.com/davoodb1371/industrial-facilities-cmms/issues/12
- شاخه فعلی کار: https://github.com/davoodb1371/industrial-facilities-cmms/tree/feat/roadmap-p0-p3-foundation-2026-12-17
- مشخصات هویت: `docs/IDENTITY_ACCESS_SPEC_FA.md`
- نقشه راه مادر: `docs/MASTER_ROADMAP_FA.md`
