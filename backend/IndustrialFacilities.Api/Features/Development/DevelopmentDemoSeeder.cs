using IndustrialFacilities.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.Development;

public sealed class DevelopmentDemoSeeder(FacilitiesDbContext db)
{
    public Task SeedAsync(CancellationToken cancellationToken = default) =>
        db.Database.ExecuteSqlRawAsync(
            """
            INSERT INTO "Tenants" ("Id", "Code", "Name", "IsActive", "CreatedAtUtc")
            VALUES ('7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0001', 'LOCAL-DEMO', 'سازمان نمونه دمو', TRUE, NOW())
            ON CONFLICT ("Id") DO NOTHING;

            INSERT INTO "Sites"
                ("Id", "TenantId", "Code", "Name", "Description", "TimeZoneId", "IsActive",
                 "CreatedAtUtc", "UpdatedAtUtc", "Version")
            VALUES
                ('7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0002',
                 '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0001',
                 'PLANT-01', 'کارخانه نمونه', 'سایت آموزشی برای آشنایی با سامانه', 'Asia/Tehran',
                 TRUE, NOW(), NOW(), 1)
            ON CONFLICT ("Id") DO NOTHING;

            INSERT INTO "AssetFamilies"
                ("Id", "TenantId", "Code", "Name", "Description", "IsActive",
                 "CreatedAtUtc", "CreatedByUserId", "UpdatedAtUtc", "UpdatedByUserId", "Version")
            VALUES
                ('7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0003',
                 '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0001',
                 'PUMP', 'پمپ‌ها', 'خانواده تجهیزات پمپاژ', TRUE, NOW(),
                 '99999999-9999-4999-8999-999999999999', NOW(),
                 '99999999-9999-4999-8999-999999999999', 1)
            ON CONFLICT ("Id") DO NOTHING;

            INSERT INTO "AssetTypes"
                ("Id", "TenantId", "AssetFamilyId", "Code", "Name", "Description",
                 "SpecificationSchemaJson", "IsActive", "CreatedAtUtc", "CreatedByUserId", "Version")
            VALUES
                ('7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0004',
                 '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0001',
                 '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0003',
                 'CENTRIFUGAL-PUMP', 'پمپ سانتریفیوژ', 'نمونه پمپ فرآیندی',
                 '{{"fields":[]}}'::jsonb, TRUE, NOW(),
                 '99999999-9999-4999-8999-999999999999', 1)
            ON CONFLICT ("Id") DO NOTHING;

            INSERT INTO "FunctionalLocations"
                ("Id", "TenantId", "SiteId", "ParentLocationId", "Code", "Name", "Description",
                 "IsActive", "CreatedAtUtc", "CreatedByUserId", "Version")
            VALUES
                ('7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0005',
                 '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0001',
                 '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0002',
                 NULL, 'UTL-PUMP-AREA', 'ناحیه پمپ‌های یوتیلیتی', 'مکان عملکردی نمونه',
                 TRUE, NOW(), '99999999-9999-4999-8999-999999999999', 1)
            ON CONFLICT ("Id") DO NOTHING;

            INSERT INTO "Assets"
                ("Id", "TenantId", "SiteId", "AssetTypeId", "FunctionalLocationId", "ParentAssetId",
                 "Code", "TagNumber", "Name", "Description", "Manufacturer", "Model", "SerialNumber",
                 "Status", "Criticality", "CommissionedOn", "InstalledOn", "SpecificationsJson",
                 "CreatedAtUtc", "CreatedByUserId", "UpdatedAtUtc", "UpdatedByUserId", "Version")
            VALUES
                ('7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0006',
                 '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0001',
                 '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0002',
                 '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0004',
                 '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0005', NULL,
                 'P-101', 'P-101', 'پمپ آب خنک‌کننده P-101',
                 'تجهیز نمونه برای تمرین ثبت و برنامه‌ریزی سرویس',
                 'Sample Manufacturer', 'CP-50', 'DEMO-P101-0001',
                 'InService', 'High', CURRENT_DATE - 1000, CURRENT_DATE - 1000,
                 '{{"flowRate":"50 m3/h","motorPower":"15 kW"}}'::jsonb,
                 NOW(), '99999999-9999-4999-8999-999999999999',
                 NOW(), '99999999-9999-4999-8999-999999999999', 1)
            ON CONFLICT ("Id") DO NOTHING;

            INSERT INTO "TenantMemberships"
                ("Id", "TenantId", "UserId", "IsActive", "CreatedAtUtc", "CreatedByUserId",
                 "RevokedAtUtc", "Version")
            VALUES
                ('7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0007',
                 '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0001',
                 '99999999-9999-4999-8999-999999999999', TRUE, NOW(),
                 '99999999-9999-4999-8999-999999999999', NULL, 1)
            ON CONFLICT ("Id") DO NOTHING;

            INSERT INTO "TenantMembershipRoles"
                ("MembershipId", "RoleCode", "AssignedAtUtc", "AssignedByUserId")
            VALUES
                ('7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0007', 'TenantAdmin', NOW(),
                 '99999999-9999-4999-8999-999999999999'),
                ('7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0007', 'AssetManager', NOW(),
                 '99999999-9999-4999-8999-999999999999'),
                ('7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0007', 'MaintenancePlanner', NOW(),
                 '99999999-9999-4999-8999-999999999999'),
                ('7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0007', 'Technician', NOW(),
                 '99999999-9999-4999-8999-999999999999')
            ON CONFLICT ("MembershipId", "RoleCode") DO NOTHING;

            INSERT INTO "PreventiveMaintenancePlans"
                ("Id", "TenantId", "SiteId", "AssetId", "Code", "Title", "Description",
                 "Frequency", "IntervalValue", "AnchorDayOfMonth", "AnchorIsMonthEnd",
                 "NextDueOn", "LeadTimeDays", "AutoGenerateWorkOrder", "IsActive",
                 "LastGeneratedAtUtc", "CreatedAtUtc", "CreatedByUserId",
                 "UpdatedAtUtc", "UpdatedByUserId", "Version")
            VALUES
                ('7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0008',
                 '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0001',
                 '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0002',
                 '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0006',
                 'PM-P101-30D', 'سرویس دوره‌ای پمپ P-101',
                 'بررسی نشتی، صدا، لرزش، وضعیت کوپلینگ و گریس‌کاری طبق دستورالعمل تأییدشده کارخانه.',
                 'Days', 30, EXTRACT(DAY FROM CURRENT_DATE)::integer,
                 CURRENT_DATE = (date_trunc('month', CURRENT_DATE) + INTERVAL '1 month - 1 day')::date,
                 CURRENT_DATE, 30, FALSE, TRUE, NULL, NOW(),
                 '99999999-9999-4999-8999-999999999999', NOW(),
                 '99999999-9999-4999-8999-999999999999', 1)
            ON CONFLICT ("Id") DO NOTHING;

            UPDATE "TenantMemberships"
            SET "DisplayName" = COALESCE("DisplayName", 'مدیر نمونه')
            WHERE "TenantId" = '7d3e2d10-72e9-4ad3-9bc5-4f4d0b1a0001'
              AND "UserId" = '99999999-9999-4999-8999-999999999999';
            """,
            cancellationToken);
}
