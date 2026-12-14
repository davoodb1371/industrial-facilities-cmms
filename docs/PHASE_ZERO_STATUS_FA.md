# وضعیت اجرایی پروژه — فاز صفر و برش اول بانک تجهیزات

- تاریخ آخرین بازبینی: ۱۴ دسامبر ۲۰۲۶
- نسخه وضعیت: 0.2
- مخزن: https://github.com/davoodb1371/industrial-facilities-cmms
- شاخه اصلی: `main`
- شاخه توسعه بانک تجهیزات: `feature/asset-registry-core`

## ۱. هویت و استقلال مخزن

- [x] مخزن مستقل و Public ساخته شده است.
- [x] هیچ کد یا وابستگی از DABERIA یا DABERIA-Mobile-Connect وارد نشده است.
- [x] چهار قانون غیرقابل مذاکره محصول در منشور ثبت شده است.
- [x] مجوز متن‌باز به‌صورت خودکار اعطا نشده؛ انتخاب License به تصمیم مالک موکول است.

## ۲. مستندات مرجع و حافظه پروژه

- [x] منشور پروژه و نقشه راه مادر.
- [x] بنچمارک محصولات CMMS/EAM جهان.
- [x] طبقه‌بندی تجهیزات و کتابخانه اولیه فعالیت‌های نگهداری.
- [x] ماتریس اولیه ISO و الزامات قابل بررسی ایران.
- [x] تصمیم‌های معماری و دفتر تصمیم‌ها.
- [x] مدل مفهومی داده.
- [x] استاندارد فرم‌های قابل چاپ و مشخصات گزارش‌های مدیریتی/KPI.
- [x] مشخصات بانک تجهیزات و فیلدهای اختصاصی پویا.
- [x] راهبرد تست، امنیت، مشارکت و دفتر منابع.

## ۳. نمونه فنی Android و Windows

مسیر: `apps/client/`

- [x] پوسته Flutter با زبان پیش‌فرض فارسی و راست‌چین.
- [x] طراحی واکنش‌گرا برای اندازه موبایل و دسکتاپ.
- [x] widget test.
- [x] تولید runnerهای Android و Windows در CI.

این نسخه صرفاً پوسته اولیه رابط کاربری است؛ هنوز فرم‌ها و عملیات واقعی بانک تجهیزات در UI موبایل و Windows متصل نشده‌اند.

## ۴. Backend و بانک تجهیزات

مسیر: `backend/IndustrialFacilities.Api/`

- [x] ASP.NET Core روی .NET 10.
- [x] اتصال PostgreSQL با EF Core 10.0.16 و Npgsql EF provider 10.0.4.
- [x] Tenant و Site.
- [x] Asset Family و Asset Type.
- [x] Functional Location درختی.
- [x] Asset با Tag، سازنده، مدل، سریال، وضعیت و Criticality.
- [x] Specification Schema پویا برای ویژگی‌های اختصاصی هر Asset Type.
- [x] اعتبارسنجی نوع داده و Required fields در مشخصات تجهیز.
- [x] فیلتر Tenant/Site در Foreign Keyهای مرکب و مجوزهای API.
- [x] AuditEvent برای ایجاد و ویرایش داده‌های اصلی.
- [x] Version و optimistic concurrency برای ویرایش Asset.
- [x] SQL migration شماره 001 با history table.
- [x] تست‌های یکپارچه با PostgreSQL واقعی در GitHub Actions — در انتظار نتیجه CI شاخه.

**محدودیت‌های برش فعلی:** اتصال به صادرکننده JWT/OIDC واقعی باید با Authority/Audience مشتری پیکربندی شود؛ صدور توکن و مدیریت کاربران هنوز ماژول مستقل دارند. Import/Export تجهیزات، QR، ضمیمه‌ها، تاریخچه جابه‌جایی، روش امتیازدهی بحرانی‌بودن و UI عملیاتی در مراحل بعد هستند.

## ۵. نتیجه ساخت و تست نمونه فنی اولیه

GitHub Actions — Product CI شماره ۱۳، روی commit `980d4286c6a243151953daee73d00711bf0e717d`:

| Job | نتیجه |
|---|---|
| Documentation integrity | موفق |
| .NET API build + integration tests | موفق |
| Flutter format + analyze + widget tests | موفق |
| Android debug APK | موفق |
| Windows desktop build | موفق |

دو Artifact آزمایشی برای Android و Windows ساخته شده‌اند. این Artifactها خروجی نمونه فنی 0.1 هستند، نه انتشار تجاری یا نسخه عملیاتی بانک تجهیزات.

اجرای شماره ۱۳:
https://github.com/davoodb1371/industrial-facilities-cmms/actions/runs/49226411967

## ۶. خط CI برای برش اول بانک تجهیزات

شاخه `feature/asset-registry-core` اکنون دارای موارد زیر است:
- سرویس PostgreSQL در job تست API.
- تست‌های tenant isolation، authorization، validation پویا، audit trail و optimistic concurrency.
- SQL migration درون اسمبلی API.
- تست format، analyzer، Flutter، Android و Windows از همان pipeline محصول.

نتیجه CI این شاخه باید پس از push/PR جداگانه بررسی شود. تا پیش از موفقیت همه jobها، این برش «تأییدشده» تلقی نمی‌شود.

## ۷. گام بعدی

پس از سبز شدن CI و بازبینی کد بانک تجهیزات:
1. ایجاد PR و ادغام کنترل‌شده به main.
2. ساخت UI بانک تجهیزات در Flutter برای Android و Windows.
3. فرم ایجاد خانواده و نوع تجهیز با Specification Schema قابل تعریف توسط مدیر.
4. فرم شناسنامه دارایی، مکان عملکردی، درخت زیرتجهیز و جست‌وجو.
5. QR/Barcode، import Excel و گزارش خطای ورود گروهی.
6. سپس موتور Job Plan و برنامه‌ریزی تقویمی/کارکردی.

**قاعده:** هیچ مرحله‌ای با ظاهر صفحه یا موفقیت build به‌تنهایی تکمیل‌شده محسوب نمی‌شود؛ API، داده، مجوز، خطا، تاریخچه و تست باید همراه آن کامل باشند.
