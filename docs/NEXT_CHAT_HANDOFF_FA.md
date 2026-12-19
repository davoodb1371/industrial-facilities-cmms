## اصلاح مدیریت 401 هم‌زمان در شروع برنامه — ۱۹ دسامبر ۲۰۲۶

- داشبورد هنگام بازیابی، فهرست تجهیزات، دستورکارها و PMهای سررسیدشده را هم‌زمان می‌خواند.
- چون refresh tokenهای OIDC چرخشی‌اند، پاسخ 401 هم‌زمان از چند endpoint نباید باعث ارسال چندباره refresh token واحد شود.
- SessionRefreshCoordinator در کلاینت اضافه شده است: درخواست‌هایی که با توکن ردشده 401 می‌گیرند، یک عملیات refresh مشترک را انتظار می‌کشند.
- اگر درخواست دیگری پیش از ورود درخواست بعدی به هماهنگ‌کننده، توکن را تازه کرده باشد، درخواست دوم همان توکن جدید را reuse می‌کند.
- کلید Idempotency در retry عملیات تغییردهنده حفظ می‌شود و هر درخواست فقط یک بار retry خواهد شد.
- تست‌های هم‌زمانی، تلاش مجدد بعد از پاسخ ناموفق و پاک‌شدن lock پس از exception اضافه شده‌اند.
- این اصلاح در شاخه PR13 انجام می‌شود؛ main تغییر نمی‌کند و PR به‌صورت Draft باقی می‌ماند تا CI همان SHA تکمیل شود.
- این کار رفع race condition کلاینت است؛ تأیید رفع 401 واقعی روی سرور/حساب سازمانی همچنان منوط به اجرای CI جدید و آزمون با همان endpoint و حساب کاربر است.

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
- آخرین commit ثبت‌شده در شاخه هنگام این تحویل: `44ee357c22549c0b781caf6f00d92d553e417927`.
- Product CI Run 565 روی همین commit در صف/در حال اجراست؛ Documentation CI Run 588 نیز باید تأیید شود. نتیجه سبز Product CI هنوز اثبات نشده است.

## کار انجام‌شده در این مرحله

- [x] بررسی مجدد دسترسی GitHub، PRها، شاخه و commit مرجع.
- [x] شاخه مستقل P0–P3 ساخته شد.
- [x] اعتبارسنجی startup برای Production/Staging اضافه شد: نبودن OIDC Authority HTTPS یا Audience باید باعث توقف startup شود.
- [x] زمان‌بند PM قابل غیرفعال‌سازی از config شد؛ تست‌های یکپارچه آن را خاموش می‌کنند تا قبل از Migration دیتابیس تست اجرا نشود.
- [x] تست‌های واحد برای اعتبارسنجی Authority و Audience اضافه شد.
- [x] سند اولویت‌های P0 تا P3 در `docs/DEVELOPMENT_PRIORITY_P0_P3_FA.md` ایجاد شد.
- [x] همین یادداشت ادامه‌کار در `docs/NEXT_CHAT_HANDOFF_FA.md` ایجاد شد.
- [ ] نتیجه CI شاخه جدید هنوز باید خوانده و تأیید شود (Product CI Run 565؛ Documentation CI Run 588).
- [x] PR شماره ۸ به‌صورت Draft و روی شاخه PR7 باز شد.
- [ ] Product CI آخرین commit باید سبز شود؛ سپس PR از Draft خارج و diff بازبینی شود. تا آن زمان merge نکن.

## مرزهای مهم — چه چیزی هنوز کامل نشده است؟

- کد سرور داخلی ASP.NET Core Identity + OpenIddict اکنون روی شاخه PR8 وجود دارد: Authorization Code + PKCE S256، discovery/authorize/token/revoke/end-session، access token کوتاه‌عمر، refresh rotation با leeway سی‌ثانیه‌ای، اعتبارسنجی زنده token/authorization entry، خروج مرورگر و revoke از کلاینت Android/Windows، و تست‌های E2E چرخه ورود/چرخش/replay/logout اضافه شده‌اند. این قابلیت‌ها تا سبزشدن Product CI و تأیید اجرای E2E تکمیل‌شده محسوب نمی‌شوند.
- bootstrap یک‌باره TenantAdmin از طریق فرمان deployment با env config اضافه شده است؛ دعوت عضو، بازیابی رمز و گردش کامل MFA هنوز باقی است. بنابراین P0 هنوز بسته نشده است.
- P1: Offline read-only cache موجود است؛ Offline write outbox و sync مطمئن هنوز پیاده‌سازی نشده است.
- P2: QR تولیدی در کلاینت وجود دارد، اما اسکن end-to-end و PM meter/condition/event چندمحرکی کامل نیست.
- P3: inventory/BOM/transactions، Permit-to-Work/LOTO/JSA و داده خام کامل قابلیت اطمینان هنوز پیاده‌سازی نشده‌اند.
- APK فعلی Debug است؛ Release امضاشده و تست روی گوشی واقعی هنوز اثبات نشده‌اند.
- Windows build موفق قبلی اثبات اجرای برنامه روی رایانه مشتری نیست. بسته Windows قبلی به PostgreSQL portable جداگانه نیاز دارد.

## ترتیب ادامه کار

1. همین شاخه را fetch کن؛ diff و CI آخرین commit را بررسی کن.
2. در صورت سبز بودن CI، PR آن را به شاخه `fix/windows-demo-auth-session-401` باز کن (PR وابسته به PR7).
3. P0 را کامل کن: ابتدا CI آخرین commit را سبز کن؛ سپس دعوت عضو، بازیابی رمز، MFA، UX/تست‌های آن و اعتبارسنجی ذخیره امن token در Android/Windows را تکمیل کن. بعد از تأیید E2E چرخه ورود/خروج، دروازه خروج P0 را بازبینی کن.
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


## تحویل اجرایی تکمیلی — ۱۷ دسامبر ۲۰۲۶

**شاخه:** feat/roadmap-p0-p3-foundation-2026-12-17  
**آخرین commit ثبت‌شده در این یادداشت:** 44ee357c22549c0b781caf6f00d92d553e417927  
**PR8:** باز و Draft، base روی PR7؛ هیچ PR یا commitی به main ادغام نشده است.

### کارهای کدنویسی اضافه‌شده
- تعمیر فایل خراب apps/client/lib/src/api_client.dart و حذف بخش تکراری؛ تکمیل بازیابی session identity با Bearer token.
- رفع خطای نحوی ApiFactory.cs، genericهای Future.wait و lintهای OIDC client.
- OpenIddict server: Authorization Code + PKCE S256، token/revocation/end-session endpoints، scope و native clients بدون client secret.
- access token ده‌دقیقه‌ای، refresh token چهارده‌روزه با reuse leeway سی‌ثانیه‌ای، token-entry و authorization-entry validation.
- خروج سازمانی Android/Windows: OIDC end-session، loopback callback با state برای Windows، revoke refresh token و پاک‌سازی محلی حتی در خطای شبکه.
- تست‌های جدید: PKCE authorization-code exchange، refresh rotation/replay، end-session/پاک‌شدن Identity cookie، client revocation و Windows logout callback.
- bootstrap یک‌باره TenantAdmin با تراکنش Serializable، اعتبارسنجی سازمان موجود، جلوگیری از اجرای مجدد، ثبت Audit و تست‌های مثبت/منفی.

### اجرای bootstrap در محیط استقرار
پس از ایجاد سازمان در DB و اجرای Migration، مقادیر زیر را از Secret Manager یا environment امن تزریق کن:
- Bootstrap__TenantAdmin__OrganizationCode
- Bootstrap__TenantAdmin__Email
- Bootstrap__TenantAdmin__DisplayName
- Bootstrap__TenantAdmin__Password

سپس از مسیر پروژه API فرمان --bootstrap-tenant-admin را اجرا کن. فرمان فقط وقتی کار می‌کند که OpenIddict:ServerEnabled=true باشد؛ رمز عبور را چاپ یا در Audit ذخیره نمی‌کند. این فرمان باید بعد از --migrate اجرا شود و سازمان باید از قبل وجود داشته باشد.

### CI و کارهای باز
- Documentation CI آخرین commit قبلی موفق بوده؛ در آخرین SHA بالا، Product CI Run 565 هنوز pending/در حال اجراست؛ نتیجه نهایی را از Actions بخوان.
- تست‌های جدید نوشته شده‌اند اما تا سبزشدن jobها نباید موفق فرض شوند.
- P0 هنوز باز است: Invitation flow، Password recovery، MFA end-to-end، بررسی دقیق platform-specific secure storage و آزمون روی دستگاه واقعی.
- P1/P2/P3 هنوز در این برش شروع نشده‌اند؛ به‌ترتیب بعد از بسته‌شدن P0 اجرا شوند.
- قبل از تغییر وضعیت Draft یا ادغام PR8، PR7 را هم از نظر diff و CI بازبینی کن. به هیچ عنوان بدون تأیید صریح کاربر merge به main انجام نده.


---

## بازطراحی کارگاه اجرای بازرسی — تحویل تکمیلی ۱۷ دسامبر ۲۰۲۶

**شاخه مستقل:** \`feat/inspection-workbench-ux-2026-12-17\`  
**PR:** [شماره ۱۳ — بازطراحی کارگاه اجرای بازرسی](https://github.com/davoodb1371/industrial-facilities-cmms/pull/13)  
**وضعیت PR:** باز و Draft؛ مبنا شاخه \`feat/roadmap-p0-p3-foundation-2026-12-17\` است.  
**مرز ادغام:** هیچ تغییری به \`main\` ادغام نشده است. PR13 نباید جدا از زنجیره وابسته P0–P3 به main ادغام شود.

### تغییرات اجرایی
- فرم اجرای بازرسی از پنجره کوچک و فشرده به یک کارگاه واکنش‌گرا با عرض مناسب، سربرگ، خلاصه پیشرفت، ستون اطلاعات سایت/تجهیز/دستورکار و بخش اقلام تبدیل شد.
- هر قلم به‌صورت کارت مستقل با دستور اجرا، معیار پذیرش، واحد اندازه‌گیری، سطح اهمیت و کنترل نتیجه نمایش داده می‌شود.
- وضعیت‌های مبهم قبلی در UI به «قبول / مردود / نامرتبط» تبدیل شده‌اند؛ مقادیر ذخیره‌شده قدیمی برای حفظ سازگاری API تغییر نکرده‌اند.
- برای حالت مردود و نامرتبط، توضیح یافته/دلیل فنی عدم کاربرد به‌صورت شرطی و الزامی ظاهر می‌شود.
- فیلترهای همه، نیازمند تکمیل و مردود و شمارنده‌های پیشرفت اضافه شده‌اند.
- انتخاب سایت خالی قبل از ارسال کنترل می‌شود؛ ثبت گزارش صریحاً از بستن دستورکار جدا است.
- برچسب نتیجه در چاپ A4 و برگه دستورکار نیز با UI همسان شده است.
- میان‌بر «مرکز بازرسی» به سربرگ داشبورد اضافه شده است.
- قالب کمپرسور اسکرو با آیتم‌های کولر روغن، تخلیه کندانس، حفاظ محرک و توالی بارگذاری/آلارم تکمیل‌تر شده است. هیچ حد عددی عمومی اضافه نشده؛ حدود عددی باید از OEM/پلاک همان مدل و روش مصوب سایت استخراج شوند.
- قالب‌ساز نیز باید آرایه چندنتیجه‌ای \`conditionalOnValues\` را حفظ کند تا شرط «مردود یا نامرتبط» پس از ویرایش و انتشار از دست نرود.

### فایل‌ها و تست‌ها
- \`apps/client/lib/src/forms_documents_page.dart\`
- \`apps/client/lib/src/inspection_form_logic.dart\`
- \`apps/client/lib/src/inspection_checklist_catalog.dart\`
- \`apps/client/lib/src/asset_workbench_page.dart\`
- \`apps/client/lib/src/app.dart\`
- تست منطق فرم، تست کاتالوگ چک‌لیست و تست widget برای بازشدن فرم، نمایش قبول/مردود/نامرتبط و ظاهرشدن توضیح الزامی.

### اعتبارسنجی باز
- پس از آخرین تغییرات، Product CI و Documentation CI باید روی آخرین SHA شاخه دوباره خوانده شوند؛ موفقیت اجراهای commit قدیمی‌تر، اثبات سبز بودن آخرین commit نیست.
- Flutter Analyze، تست widget/واحد، ساخت Android Debug APK و ساخت Windows Release را فقط بر اساس نتیجه نهایی همان SHA تأیید کن.
- تا پیش از سبزشدن آخرین CI، تست دستی روی Windows و Android و بازبینی تجربه توسط مالک محصول، این برش را نهایی اعلام نکن.
- برای ادامه، ابتدا آخرین head شاخه و وضعیت PR13/CI را از GitHub بخوان؛ سپس خطاهای احتمالی CI را رفع کن. PR13 باید Draft باقی بماند و هیچ ادغامی به main بدون تأیید صریح مالک انجام نشود.
