# مشخصات هویت، عضویت tenant و دسترسی

- شناسه ماژول: IDENTITY-ACCESS
- نسخه: 0.1
- تاریخ: ۱۴ دسامبر ۲۰۲۶
- شاخه توسعه: `feature/tenant-membership-access`
- وضعیت: مدل عضویت tenant و مجوز نقش‌محور در شاخه توسعه پیاده‌سازی شده؛ صدور توکن OIDC و مدیریت کاربران در برش بعدی.

## ۱. هدف و مرزهای مسئولیت

این ماژول چهار مسئله جدا را مدیریت می‌کند:

1. **Authentication:** اثبات هویت شخص/کاربر.
2. **Tenant membership:** مشخص‌کردن اینکه کاربر عضو کدام سازمان/مشتری است.
3. **Authorization:** تعیین مجوز همان کاربر در محدوده tenant انتخاب‌شده.
4. **Token/session lifecycle:** ورود، صدور access token، تمدید، خروج و لغو نشست.

این مفاهیم نباید در یک claim نقش ثابت یا یک جدول کاربران ادغام شوند.

## ۲. تصمیم فناوری

### حساب کاربری
ASP.NET Core Identity برای مدیریت حساب و چرخه عمر کاربر استفاده می‌شود: شناسه، نام کاربری/ایمیل، هش رمز، lockout، تأیید ایمیل، security stamp، نقش‌ها/claimهای عمومی و tokenهای داخلی.

### پروتکل ورود و صدور توکن
OpenIddict برای Authorization Server سازگار با OAuth 2.0 / OpenID Connect استفاده می‌شود.

نسخه پایه پیشنهادی:
- .NET 10 LTS.
- ASP.NET Core Identity / EF Core 10.0.16.
- OpenIddict stable 7.10.1؛ از OpenIddict 8 preview در production استفاده نمی‌شود تا نسخه stable منتشر و ارزیابی شود.
- PostgreSQL 18 برای داده‌های حساب، عضویت و توکن.

مستندات رسمی OpenIddict پشتیبانی ASP.NET Core 10 و .NET 10 را تأیید می‌کنند و NuGet برای بسته‌های 7.10.1 هدف net10.0 را سازگار نشان می‌دهد:
- https://documentation.openiddict.com/integrations/aspnet-core
- https://www.nuget.org/packages/OpenIddict.AspNetCore/7.10.1
- https://www.nuget.org/packages/OpenIddict.EntityFrameworkCore/7.10.1
- https://www.nuget.org/packages/OpenIddict.Server.AspNetCore/7.10.1

## ۳. پروتکل مجاز برای Android و Windows

برای کاربران نهایی:
- Authorization Code Flow.
- PKCE با روش S256 اجباری.
- استفاده از مرورگر/کاربر-عامل خارجی سیستم، نه WebView تعبیه‌شده.
- state تصادفی و یک‌بارمصرف؛ nonce برای OIDC.
- redirect URI دقیق و ثبت‌شده برای هر client.
- client عمومی بدون client secret؛ secret داخل APK یا برنامه Windows قرار نمی‌گیرد.
- access token کوتاه‌عمر و محدود به audience/scope لازم.
- refresh token rotation یا sender-constrained refresh token با تشخیص replay.
- نگهداری refresh token در فضای امن سیستم‌عامل؛ نه SharedPreferences/plain file/log.

ROPC/Password Grant و Implicit Flow برای اپ جدید انتخاب نمی‌شوند. RFC 9700 استفاده از PKCE را برای public clientها در Authorization Code Flow الزامی می‌کند و برای refresh tokenهای public client rotation یا sender-constraining می‌خواهد.

مرجع رسمی:
- https://www.rfc-editor.org/rfc/rfc9700.html
- https://documentation.openiddict.com/guides/choosing-the-right-flow.html
- https://documentation.openiddict.com/configuration/proof-key-for-code-exchange

## ۴. مدل کاربر و عضویت

### ApplicationUser
یک حساب کاربری سراسری دارد و می‌تواند در چند tenant عضو باشد. حذف یا غیرفعال‌کردن حساب باید همه عضویت‌ها و نشست‌های آن را تحت سیاست مشخص قرار دهد.

### TenantMembership
رابط بین کاربر و tenant:
- Id
- TenantId
- UserId
- IsActive
- CreatedAtUtc
- CreatedByUserId
- RevokedAtUtc
- Version

برای هر جفت TenantId/UserId فقط یک عضویت جاری وجود دارد. عضویت لغوشده حذف نمی‌شود؛ تاریخچه غیرفعال‌سازی باقی می‌ماند.

### TenantMembershipRole
نقش‌ها در سطح همان عضویت نگهداری می‌شوند، نه به‌عنوان نقش جهانی کاربر:
- MembershipId
- RoleCode
- AssignedAtUtc
- AssignedByUserId

یک کاربر می‌تواند در Tenant A مدیر نگهداری و در Tenant B فقط مشاهده‌گر باشد.

نقش‌های عملیاتی فعلی:
- TenantAdmin
- AssetManager
- AssetViewer
- MaintenancePlanner
- Technician

دسترسی خواندن بانک تجهیزات و سایت برای برنامه‌ریز نگهداری و تکنسین نیز مجاز است؛ این دو نقش برای بررسی زمینه دارایی و اجرای دستورکار به اطلاعات تجهیز نیاز دارند. این دسترسی فقط خواندنی است و مجوز ایجاد/ویرایش/بازنشسته‌کردن دارایی ایجاد نمی‌کند. MaintenancePlanner مجاز به ایجاد و مدیریت دستورکار است؛ Technician فقط عملیات اجرایی مجاز روی دستورکار تخصیص‌یافته را انجام می‌دهد.

## ۵. مرجع نهایی مجوز

Access token هویت و tenant انتخاب‌شده را اثبات می‌کند؛ اما نقش موجود در توکن به‌تنهایی منبع نهایی دسترسی نیست.

API باید در هر درخواست:
1. issuer، signature، audience، expiry و سایر شرایط توکن را اعتبارسنجی کند.
2. GUIDهای `sub` و `tenant_id` را استخراج کند.
3. عضویت فعال این UserId در TenantId را در پایگاه داده بررسی کند.
4. نقش لازم را در TenantMembershipRoles همان عضویت بررسی کند.
5. برای عضویت غیرفعال/لغوشده یا نبود نقش مجاز، درخواست را رد کند.

این سیاست باعث می‌شود لغو عضویت یا نقش، بدون انتظار برای پایان عمر access token نیز در درخواست‌های بعدی اعمال شود. نقش claim شده در token صرفاً اطلاعات هویتی کمکی است و مجوز write ایجاد نمی‌کند.

تفکیک مجوزهای عملیاتی:
- AssetRead: TenantAdmin، AssetManager، AssetViewer، MaintenancePlanner و Technician.
- AssetWrite: فقط TenantAdmin و AssetManager.
- WorkOrderWrite: TenantAdmin، AssetManager و MaintenancePlanner.
- WorkOrderExecute: TenantAdmin، AssetManager، MaintenancePlanner و Technician.

## ۶. انتخاب tenant

کاربری که عضو چند tenant است باید یک tenant فعال را در جریان مجاز ورود انتخاب کند. مقدار tenant در درخواست فقط یک «درخواست انتخاب» است؛ سرور باید پیش از صدور token عضویت فعال و مجاز بودن آن را در دیتابیس بررسی کند.

API نباید tenant را از body یا query معمولی برای تعیین scope مجوز بپذیرد. tenant context عملیاتی باید از توکن امضاشده‌ای بیاید که توسط سرور مورداعتماد صادر شده است.

## ۷. ایجاد حساب و عضویت

- ثبت‌نام عمومی و آزاد در MVP غیرفعال است.
- ایجاد کاربر از طریق دعوت مدیر tenant یا فرایند مدیریت مجاز انجام می‌شود.
- اولین TenantAdmin با فرمان bootstrap یک‌باره و محافظت‌شده توسط اپراتور سیستم ایجاد می‌شود؛ endpoint عمومی bootstrap وجود نخواهد داشت.
- دعوت‌نامه محدود به tenant، دارای انقضا و یک‌بارمصرف است.
- تغییر نقش، تعلیق یا لغو عضویت AuditEvent دارد.
- تأیید ایمیل، بازیابی رمز و MFA باید پیش از عرضه عمومی تعیین تکلیف شوند.
- حذف حساب یا تغییر رمز، نشست‌ها و refresh tokenهای مرتبط را طبق سیاست لغو می‌کند.

## ۸. نگهداری token و session

- Access token: پیش‌فرض طراحی ۱۰ دقیقه؛ قابل تنظیم در deployment.
- Refresh token: rotation در هر استفاده؛ نگهداری رابطه tokenهای یک خانواده برای تشخیص reuse.
- در صورت reuse یک refresh token باطل‌شده، نشست/خانواده token مربوط revoke و کاربر مجبور به احراز هویت مجدد می‌شود.
- refresh token خام در log یا audit ذخیره نمی‌شود.
- رویدادهای sign-in، sign-out، refresh، revoke، password reset و تغییر عضویت ثبت می‌شوند؛ رمز و token خام هرگز ثبت نمی‌شوند.
- signing/encryption certificate در production از secret/certificate store خارج از repo تأمین می‌شود؛ development key به‌هیچ‌وجه برای production استفاده نمی‌شود.
- key rotation، TLS، clock skew، issuer/audience و token lifetime در deployment manifest مستند می‌شوند.

## ۹. نقش برنامه‌های کلاینت

### Android
- Public OIDC client.
- System browser + Authorization Code + PKCE S256.
- Redirect URI ثبت‌شده در Android intent filter/app link.
- Refresh token در Android Keystore-backed secure storage.

### Windows
- Public OIDC client.
- System browser + Authorization Code + PKCE S256.
- Redirect با loopback ephemeral port یا custom URI ثبت‌شده؛ تصمیم نهایی پس از PoC redirect activation.
- Refresh token در Windows secure storage/DPAPI-backed vault.

نام client و redirect URIها در database و config محیط ثبت می‌شوند؛ هیچ client secret در بسته کلاینت منتشر نمی‌شود.

## ۱۰. معیارهای پذیرش مرحله هویت

- کاربر بدون عضویت فعال نتواند هیچ دارایی tenant را بخواند یا تغییر دهد.
- عضویت فعال فقط به همان tenant دسترسی دهد.
- role متفاوت در دو tenant مستقل اعمال شود.
- نقش viewer نتواند write کند، حتی اگر توکن claim نقش بالاتری داشته باشد.
- لغو عضویت در درخواست بعدی اعمال شود.
- کاربر چندعضوی بتواند فقط tenant مجاز را انتخاب کند.
- Authorization Code با PKCE S256 کار کند و بدون verifier معتبر کد redeem نشود.
- redirect URI ناشناخته رد شود.
- refresh rotation و reuse detection تست شود.
- logout/password reset/disable user، نشست‌ها و refresh tokenهای مربوط را طبق سیاست revoke کند.
- Android و Windows از مرورگر خارجی و secure storage استفاده کنند.
- هیچ رمز، token، secret یا signing key در repo/log قرار نگیرد.

## ۱۱. مراجع رسمی

- ASP.NET Core Identity: https://learn.microsoft.com/en-us/aspnet/core/security/authentication/identity?view=aspnetcore-10.0
- OpenIddict ASP.NET Core: https://documentation.openiddict.com/integrations/aspnet-core
- OpenIddict EF Core: https://documentation.openiddict.com/integrations/entity-framework-core
- OpenIddict authorization code flow: https://documentation.openiddict.com/guides/choosing-the-right-flow.html
- RFC 9700: https://www.rfc-editor.org/rfc/rfc9700.html

## ۱۲. وضعیت پیاده‌سازی فعلی در شاخه توسعه

در شاخه `feature/tenant-membership-access` مدل‌های `TenantMembership` و `TenantMembershipRole` و migration شماره ۰۰۲ افزوده شده‌اند. مجوزهای AssetRead و AssetWrite با `TenantMembershipAuthorizationHandler` از PostgreSQL بررسی می‌شوند؛ نقش‌های موجود در claim توکن به‌عنوان منبع مجوز استفاده نمی‌شوند. عضویت غیرفعال یا لغوشده در درخواست بعدی رد می‌شود.

در تست‌های یکپارچه، test token عمداً claim نقش `TenantAdmin` دارد؛ اما نقش واقعی عضویت از جداول TenantMembershipRoles خوانده می‌شود. در نتیجه عضویت `AssetViewer` نمی‌تواند write انجام دهد. این تست از اعتماد تصادفی به role claim جلوگیری می‌کند.

این مرحله هنوز حساب کاربری، ورود، بازیابی رمز، صدور access/refresh token یا OIDC endpoint را پیاده‌سازی نمی‌کند. UserId در این برش subject شناسه‌شده توسط issuer مورد اعتماد است و صدور/مدیریت کاربر به مرحله OpenIddict + ASP.NET Core Identity موکول شده است.

## ۱۳. نتیجه اعتبارسنجی اولیه عضویت و مجوز

در Product CI شماره ۲۷ روی commit `bf643dc4164d4bb7f80e254fc92de9cabcc28ad5`، migration شماره ۰۰۲ و Authorization Handler با PostgreSQL 18 اجرا شدند. هر ۱۵ تست API موفق شدند؛ صفر شکست و صفر skipped. تست‌ها شامل کاربر فاقد عضویت، لغو عضویت، تفاوت نقش یک کاربر بین دو tenant و رد عملیات write برای عضویت Viewer با وجود role claim بالاتر در test token هستند.

اجرای CI: https://github.com/davoodb1371/industrial-facilities-cmms/actions/runs/49237337690

این نتیجه فقط پایه عضویت و authorization را اعتبارسنجی می‌کند. صدور توکن OIDC، مدیریت کاربران، دعوت‌نامه، reset password، MFA و اتصال مرورگر خارجی هنوز در مرحله بعد هستند.
