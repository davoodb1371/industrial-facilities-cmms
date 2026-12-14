# مشخصات ماژول بانک تجهیزات و شناسنامه دارایی

- شناسه ماژول: ASSET-REGISTRY
- نسخه سند: 0.1
- تاریخ: ۱۴ دسامبر ۲۰۲۶
- وضعیت: پیاده‌سازی اولیه در شاخه `feature/asset-registry-core`

## ۱. هدف

این ماژول مرجع اصلی اطلاعات دارایی‌های فیزیکی و مکان‌های عملکردی کارخانه است. برنامه نگهداری، دستورکار، بازرسی، قطعات، خرابی و گزارش‌ها در فازهای بعدی باید به شناسه‌های پایدار همین ماژول متصل شوند.

## ۲. مدل مفهومی

### سلسله‌مراتب سازمانی
`Tenant → Site/Plant → Functional Location → Asset`

- Tenant محدوده مالکیت داده مشتری است.
- Site یک کارخانه/سایت عملیاتی در tenant است.
- Functional Location موقعیت یا نقش عملیاتی در ساختار کارخانه است و می‌تواند درخت والد/فرزند داشته باشد.
- Asset تجهیز فیزیکی مستقل با کد، Tag، شماره سریال و عمر عملیاتی است.
- Asset می‌تواند در یک Functional Location نصب شود و در صورت نیاز Parent Asset داشته باشد.
- تعویض یک Asset نباید تاریخچه Functional Location را حذف کند.

### طبقه‌بندی تجهیز
`Tenant → Asset Family → Asset Type → Asset`

- Asset Family خانواده‌ای مانند پمپ، دیگ، کمپرسور یا تابلو برق است.
- Asset Type نوع مشخصی از خانواده است، مانند پمپ سانتریفیوژ یا پمپ دنده‌ای.
- هر Asset Type یک Specification Schema تعریف می‌کند.
- هر Asset مقادیر واقعی مشخصات را مطابق Schema نوع خودش ذخیره می‌کند.

خانواده‌ها و نوع‌ها tenant-scoped هستند؛ در نسخه بعدی می‌توان کتابخانه الگوهای عمومی را برای کپی‌کردن به tenant جدید اضافه کرد. الگوهای عمومی نباید امکان دست‌کاری داده‌های مشتری را داشته باشند.

## ۳. مشخصات اختصاصی پویا

برای جلوگیری از hard-code شدن ویژگی هر تجهیز، هر Asset Type یک سند JSON با ساختار زیر دارد:

```json
{
  "fields": [
    {
      "code": "powerKw",
      "label": "توان",
      "dataType": "decimal",
      "unit": "kW",
      "required": true
    },
    {
      "code": "flowM3H",
      "label": "دبی",
      "dataType": "decimal",
      "unit": "m3/h",
      "required": false
    },
    {
      "code": "voltageV",
      "label": "ولتاژ",
      "dataType": "integer",
      "unit": "V",
      "required": false
    }
  ]
}
```

انواع داده در نسخه اولیه:
- `text`
- `decimal`
- `integer`
- `boolean`
- `date`
- `enum` همراه با آرایه `options`

مقادیر هر Asset به شکل JSON object ذخیره می‌شوند. در زمان ایجاد و ویرایش دارایی، سرور موارد زیر را کنترل می‌کند:
- schema باید دارای آرایه fields باشد.
- کد فیلدها باید معتبر و بدون تکرار باشند.
- نوع داده باید از فهرست مجاز باشد.
- فیلدهای required باید مقدار داشته باشند.
- مقدار هر فیلد باید با نوع تعریف‌شده تطبیق کند.
- فیلد تعریف‌نشده پذیرفته نمی‌شود.
- enum فقط یکی از گزینه‌های مجاز را می‌پذیرد.

این ساختار یک DSL داخلی نسخه اول است، نه پیاده‌سازی کامل استاندارد JSON Schema. توسعه validation برای حداقل/حداکثر، pattern، precision، طول متن و migration نسخه schema در فاز بعد انجام می‌شود.

## ۴. فیلدهای شناسنامه دارایی

### هویت و طبقه‌بندی
- Asset ID یکتا و Code.
- Tag Number.
- Name و Description.
- Asset Family و Asset Type.
- Tenant و Site.
- Functional Location و Parent Asset.
- وضعیت عملیاتی.
- درجه بحرانی‌بودن.

### مشخصات سازنده
- Manufacturer.
- Model.
- Serial Number.
- تاریخ راه‌اندازی و نصب.
- مشخصات اختصاصی پویا از Schema نوع تجهیز.

### وضعیت و کنترل
وضعیت‌های نسخه اولیه:
- InService
- Standby
- UnderMaintenance
- OutOfService
- Retired

سطوح بحرانی‌بودن نسخه اولیه:
- Low
- Medium
- High
- Critical

تعیین سطح بحرانی‌بودن صرفاً یک انتخاب در فرم نیست؛ روش امتیازدهی و شواهد ارزیابی ریسک در فاز بعد ثبت می‌شود.

## ۵. API نسخه اول

تمام مسیرهای دارایی زیر `/api/v1` و نیازمند احراز هویت هستند. Tenant ID از claim امضاشده `tenant_id` استخراج می‌شود و کلاینت حق انتخاب یا جعل tenant از طریق body/query را ندارد.

### Site
- `GET /api/v1/sites`
- `POST /api/v1/sites`

### Asset Family
- `GET /api/v1/asset-families`
- `POST /api/v1/asset-families`

### Asset Type
- `GET /api/v1/asset-families/{familyId}/types`
- `POST /api/v1/asset-families/{familyId}/types`

### Functional Location
- `GET /api/v1/sites/{siteId}/locations`
- `POST /api/v1/sites/{siteId}/locations`

### Asset
- `GET /api/v1/assets`
- `POST /api/v1/assets`
- `GET /api/v1/assets/{assetId}`
- `PUT /api/v1/assets/{assetId}`

Queryهای اولیه فهرست:
- `siteId`
- `assetTypeId`
- `status`
- `search`
- `limit` با سقف ۲۰۰ رکورد

## ۶. نقش‌ها و سطح دسترسی

در نسخه اولیه API از JWT Bearer و claimهای اعتبارسنجی‌شده استفاده می‌کند. صدور/مدیریت حساب و اتصال به IdP در یک ماژول هویت مستقل پیاده‌سازی خواهد شد.

| نقش | مشاهده | ایجاد/ویرایش |
|---|---:|---:|
| TenantAdmin | بله | بله |
| AssetManager | بله | بله |
| AssetViewer | بله | خیر |

برای تمام درخواست‌ها، claimهای معتبر `sub` و `tenant_id` لازم هستند. در CI از یک Authentication Handler مخصوص تست استفاده می‌شود؛ این Handler فقط در پروژه تست ثبت می‌شود و وارد API تولیدی نیست.

## ۷. یکپارچگی و امنیت داده

- Foreign Keyهای مرکب Tenant/Site در PostgreSQL جلوی اتصال تجهیز به سایت یا نوع متعلق به tenant دیگر را می‌گیرند.
- کد Asset در سطح tenant یکتا است.
- کد Site در سطح tenant یکتا است.
- کد Functional Location در سطح Site یکتا است.
- Tag Number در سطح Site یکتا است.
- Asset حذف فیزیکی نمی‌شود؛ خروج از چرخه با وضعیت Retired ثبت می‌شود.
- برای ویرایش Asset، `ExpectedVersion` لازم است.
- Version به‌عنوان concurrency token در PostgreSQL بررسی می‌شود؛ ویرایش قدیمی با 409 رد می‌شود.
- ایجاد و ویرایش Asset/Family/Type/Location/Site همراه AuditEvent در همان SaveChanges ثبت می‌شود.
- رویداد ممیزی باید شامل tenant، actor، entity، action، زمان UTC، correlation ID و جزئیات تغییر باشد.

## ۸. Migration دیتابیس و اجرای محلی

نسخه اولیه schema به‌صورت SQL migration شماره `001_InitialAssetRegistry` نگهداری می‌شود. migration فقط یک بار در هر دیتابیس و با تراکنش اجرا می‌شود و تاریخچه آن در `__SchemaMigrations` ثبت می‌شود.

برای محیط توسعه محلی:
1. PostgreSQL را با `infrastructure/docker-compose.dev.yml` اجرا کنید.
2. مقدار `ConnectionStrings__DefaultConnection` را تنظیم کنید.
3. دستور `dotnet run --project backend/IndustrialFacilities.Api/IndustrialFacilities.Api.csproj -- --migrate` را اجرا کنید.
4. API را با `dotnet run --project backend/IndustrialFacilities.Api/IndustrialFacilities.Api.csproj` بالا بیاورید.
5. برای دسترسی API در محیط واقعی، تنظیمات Authority و Audience برای یک OpenID Connect/JWT issuer معتبر لازم است.

مقادیر و رمزهای Compose فقط برای توسعه محلی هستند و نباید در شبکه کارخانه یا محیط تولید استفاده شوند.

## ۹. معیار پذیرش این برش

- ایجاد Site، Family و Type.
- تعریف Schema پویا برای نوع تجهیز جدید بدون تغییر کد.
- اعتبارسنجی Required، نوع داده و فیلدهای ناشناخته.
- ایجاد و فهرست Asset و دریافت شناسنامه.
- ایجاد Functional Location والد/فرزند.
- جلوگیری از اتصال داده بین دو tenant.
- رد درخواست بدون احراز هویت.
- ثبت AuditEvent برای تغییرات اصلی.
- رد ویرایش با Version قدیمی.
- اجرای migration و تست یکپارچه روی PostgreSQL واقعی در GitHub Actions.

## ۱۰. موارد عمداً خارج از اولین برش

- واردسازی Excel/CSV و گزارش خطای ردیفی.
- QR Code و چاپ برچسب تجهیز.
- تصویر پلاک، نقشه، دفترچه سازنده و پیوست‌ها.
- فیلدهای محاسباتی، جداول تکرارشونده و validation پیشرفته.
- روش امتیازدهی بحرانی‌بودن.
- جابه‌جایی تجهیز بین مکان‌ها با history.
- بازنشسته‌کردن تجهیز با گردش تأیید.
- API برای مدیریت کتابخانه عمومی خانواده‌ها.

## وضعیت اعتبارسنجی

این برش در Product CI شماره ۲۱ روی commit `eb287f8f6a522a769e6b7548884d4a63d2ef783b` با موفقیت build و تست شده است. هر ۱۲ تست API روی PostgreSQL 18 موفق شدند. این تأیید خودکار، جایگزین اتصال به IdP واقعی، تست میدانی و بازبینی امنیت production نیست.

## ۱۱. منبع نهایی نقش‌ها

در شاخه `feature/tenant-membership-access`، نقش مجاز از جدول TenantMembershipRoles متصل به عضویت فعال کاربر در tenant انتخاب‌شده خوانده می‌شود. API به role claim توکن برای اعطای AssetRead یا AssetWrite اعتماد نمی‌کند. بنابراین نقش Viewer حتی در صورت وجود claim نقش بالاتر در توکن نمی‌تواند عملیات write انجام دهد. جزئیات مدل در `docs/IDENTITY_ACCESS_SPEC_FA.md` ثبت شده است.
