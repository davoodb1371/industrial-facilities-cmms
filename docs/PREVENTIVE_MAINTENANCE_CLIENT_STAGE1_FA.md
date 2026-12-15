# اتصال رابط کاربری نگهداری پیشگیرانه

ماژول نگهداری پیشگیرانه در کلاینت Flutter واحد پروژه برای Android و Windows ارائه شده است.

## قابلیت‌ها
- اتصال به API با نشانی سرویس و Bearer token؛ توکن در حافظه صفحه باقی می‌ماند و در دیسک ذخیره نمی‌شود.
- نمایش برنامه‌ها، وضعیت سررسید و تجهیزات قابل انتخاب.
- ایجاد و ویرایش برنامه با تناوب روزانه، هفتگی، ماهانه و سالانه.
- تنظیم تاریخ اولین/سررسید بعدی، فاصله هشدار و تولید خودکار دستورکار.
- مشاهده سوابق تولید دستورکار.
- اجرای دستی تولید دستورکارهای سررسیدشده.

## API
- \`GET /api/v1/preventive-maintenance/assets\`
- \`GET /api/v1/preventive-maintenance/plans\`
- \`GET /api/v1/preventive-maintenance/plans/due\`
- \`GET /api/v1/preventive-maintenance/plans/{id}/history\`
- \`POST /api/v1/preventive-maintenance/plans\`
- \`PUT /api/v1/preventive-maintenance/plans/{id}\`
- \`POST /api/v1/preventive-maintenance/generate-due\`

فهرست تجهیزات به ۵۰۰ مورد اولِ غیرمتروک در مستأجر احرازشده محدود می‌شود. API همچنان مرجع نهایی کنترل مستأجر و مجوزهاست.

## نکته اتصال
سرور باید JWT bearer را با Authority و Audience معتبر پیکربندی کرده باشد. برای Android، از آدرس IP یا DNS سرور استفاده شود؛ نشانی 127.0.0.1 به خود تلفن اشاره می‌کند.
