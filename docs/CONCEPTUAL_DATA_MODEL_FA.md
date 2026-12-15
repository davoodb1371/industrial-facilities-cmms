# مدل مفهومی داده — نسخه اولیه

- نسخه: 0.1
- وضعیت: مفهومی؛ schema فیزیکی پس از بررسی use caseها و PoC تدوین می‌شود.
- تاریخ: ۱۴ دسامبر ۲۰۲۶

## ۱. اصول

- هر موجودیت مهم شناسه پایدار و tenant/site scope مشخص دارد.
- روابط تجهیز، مکان، سیستم و زیرتجهیز باید قابل تاریخچه باشند.
- داده فنی قابل تنظیم است، اما برای فیلدهای کلیدی نباید فقط یک blob JSON غیرقابل اعتبارسنجی داشت.
- سوابق عملیات به‌صورت append/event history نگهداری شوند.
- حذف فیزیکی برای سوابق تأییدشده ممنوع یا محدود به سیاست retention و مجوز ویژه است.
- مرجع، نسخه و مالک هر برنامه، فرم، استاندارد و معیار پذیرش ثبت می‌شود.

## ۲. دامنه‌ها و موجودیت‌های پیشنهادی

### Organization & Identity
- Tenant / Organization
- Site / Plant / Department / Area / Location
- User / Group / Role / Permission
- Team / Contractor / Competency / Authorization

### Asset Management
- Asset / FunctionalLocation
- AssetClass / AssetFamily / AssetType
- AssetRelationship / ParentChild / InstalledAt
- AssetAttributeDefinition / AssetAttributeValue
- AssetDocument / TechnicalDocument / Attachment
- CriticalityAssessment / RiskAssessment
- Meter / MeterReading

### Maintenance Planning
- MaintenanceStrategy
- JobPlan / JobPlanRevision
- JobPlanTask / InspectionPoint
- TriggerDefinition / ScheduleRule
- AcceptanceCriteria / MeasurementMethod
- SkillRequirement / ToolRequirement / PartRequirement
- RegulatoryRequirement / Certificate

### Work Management
- WorkRequest
- WorkOrder / WorkOrderTask
- WorkAssignment / LaborEntry / DowntimeEntry
- WorkStatusHistory / Approval / PermitReference
- WorkMeasurement / WorkEvidence
- Defect / FailureEvent / FailureMode / FailureCause
- CorrectiveAction / RootCauseAnalysis

### Overhaul & Shutdown
- OverhaulProject / ShutdownWindow
- ProjectTask / Milestone / ResourcePlan
- AsFoundInspection / AsLeftInspection
- QualityCheck / CommissioningTest / ReturnToService

### Inventory & Cost
- Part / PartCategory / PartCatalog
- Warehouse / StockLocation / StockBalance
- StockTransaction / Reservation / Issue / Return
- Supplier / PurchaseRequestReference
- CostEntry / Budget / Warranty

### Documents & Forms
- FormTemplate / FormTemplateRevision
- FormFieldDefinition / FormSection
- GeneratedDocument / DocumentRevision
- SignatureRecord / ApprovalRecord
- AuditEvent / IntegrityHash / RetentionPolicy

### Reporting & Integration
- KPI definition / KPI version
- ReportDefinition / ReportRun / ReportFilter
- IntegrationEndpoint / ExternalReference
- SyncDevice / SyncCursor / OutboxCommand / ConflictRecord

## ۳. روابط کلیدی

- یک Tenant می‌تواند چند Site داشته باشد.
- یک Site می‌تواند چند Functional Location، سیستم و Asset داشته باشد.
- هر Asset به یک AssetType و AssetFamily متصل می‌شود.
- Asset می‌تواند parent/child و duty/standby relationship داشته باشد.
- هر Asset می‌تواند چند Meter، MeasurementPoint، Document و MaintenancePlan داشته باشد.
- JobPlan Revisionهای immutable دارد و از آن WorkOrder ایجاد می‌شود.
- WorkOrder چند Task، Assignment، Measurement، Evidence، PartTransaction و Approval دارد.
- FailureEvent به Asset و در صورت شناسایی به WorkOrder/FailureMode/FailureCause متصل است.
- GeneratedDocument به رکورد مبدأ، نسخه قالب، نسخه JobPlan/WorkOrder و checksum متصل است.
- هر رویداد sync با دستگاه، کاربر، tenant، شناسه idempotency و نتیجه سرور مرتبط است.

## ۴. مفاهیم جدا که نباید یکی شوند

### Asset vs Functional Location
Asset تجهیز فیزیکی با هویت/سریال و عمر مستقل است. Functional Location محل یا نقش عملکردی در ساختار کارخانه است. تعویض یک پمپ نباید تاریخچه مکان نصب را پاک کند.

### Work Request vs Work Order
Work Request اعلام نیاز/عیب است. Work Order مجوز و برنامه اجرای کار با منابع، مراحل، مسئول و نتیجه است. یک درخواست می‌تواند رد شود، به چند دستورکار تبدیل شود یا به درخواست مشابه متصل شود.

### Job Plan vs Maintenance Schedule
Job Plan شرح روش و چک‌لیست انجام فعالیت است. Schedule/Plan Trigger تعیین می‌کند چه زمانی یا به چه دلیل کار ایجاد شود. چند Schedule می‌توانند از یک Job Plan استفاده کنند.

### Measurement vs Meter Reading
Meter Reading شمارنده انباشتی (ساعت، سیکل، حجم) است. Measurement قرائت نقطه‌ای (دما، ارتعاش، فشار، ضخامت و غیره) است.

### Form Template vs Generated Record
Template نسخه قابل طراحی فرم است. Generated Document snapshot نهایی یک رکورد با داده و نسخه قالب مشخص است.

### Status vs Event History
وضعیت فعلی برای نمایش سریع است. تاریخچه رخداد باید تغییرهای واقعی، زمان، کاربر و دلیل را حفظ کند.

## ۵. مدل توسعه‌پذیری

- تعریف خانواده و نوع تجهیز در داده پیکربندی ذخیره شود، نه در enumهای ثابت کد.
- مشخصات اختصاصی با تعریف فیلد، نوع، واحد، validation و schema version مدیریت شود.
- داده‌های فیلد پویا باید قابلیت جست‌وجو/گزارش کنترل‌شده داشته باشند؛ برای فیلدهای کلیدی عملکردی از ستون‌های نوع‌دار یا indexهای مناسب استفاده شود.
- قالب Job Plan و Form با Revision منتشر شوند.
- تغییر تعریف فیلد نباید داده تاریخی را بی‌صدا بازتفسیر کند؛ migration یا compatibility rule لازم است.

## ۶. چندمستاجری و امنیت

- tenant id باید در تمام queryها و مسیرهای دسترسی اعمال شود.
- server authorization مرجع نهایی است؛ UI صرفاً تجربه کاربر را کنترل می‌کند.
- آزمون cross-tenant access به‌عنوان تست امنیتی اجباری است.
- مستندات و فایل‌ها باید همان scope مجوز رکورد مبدأ را رعایت کنند.
- Tenant context از توکن معتبر و عضویت کاربر تعیین شود، نه از ورودی دلخواه کلاینت.

## ۷. تصمیم‌های باز

- استراتژی فیزیکی چندمستاجری و row-level security.
- انتخاب event sourcing کامل یا audit log append-only در کنار جدول‌های عملیاتی.
- مدل نگهداری داده‌های پویا و قابلیت گزارش‌گیری آن.
- سیاست شناسه‌ها و شماره‌گذاری تجهیز.
- retention و legal hold برای اسناد.
- partitioning و آرشیو داده‌های حجیم.

## ۸. مدل هویت و عضویت tenant

- ApplicationUser: حساب سراسری یک کاربر در سامانه هویت؛ شناسه subject آن به‌عنوان UserId در عضویت‌ها استفاده می‌شود.
- TenantMembership: رابطه یکتای TenantId/UserId، وضعیت فعال/لغوشده، زمان ایجاد/لغو و نسخه همزمانی.
- TenantMembershipRole: یک یا چند RoleCode برای همان عضویت؛ نقش‌ها tenant-scoped هستند و به‌صورت global روی User ذخیره نمی‌شوند.
- Access Token هویت `sub` و tenant انتخاب‌شده `tenant_id` را حمل می‌کند؛ API مجوز مؤثر را از عضویت فعال و نقش‌های همان tenant در دیتابیس استخراج می‌کند.
- کاربر می‌تواند در tenantهای مختلف نقش‌های متفاوت داشته باشد. انتخاب tenant در ورود فقط پس از اعتبارسنجی عضویت مجاز است.
