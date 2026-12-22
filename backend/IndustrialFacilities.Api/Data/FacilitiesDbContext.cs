using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Domain.Enums;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Identity.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Data;

public sealed class FacilitiesDbContext(DbContextOptions<FacilitiesDbContext> options)
    : IdentityDbContext<ApplicationUser, IdentityRole<Guid>, Guid>(options)
{
    public DbSet<Tenant> Tenants => Set<Tenant>();
    public DbSet<Site> Sites => Set<Site>();
    public DbSet<AssetFamily> AssetFamilies => Set<AssetFamily>();
    public DbSet<AssetType> AssetTypes => Set<AssetType>();
    public DbSet<FunctionalLocation> FunctionalLocations => Set<FunctionalLocation>();
    public DbSet<Asset> Assets => Set<Asset>();
    public DbSet<AssetBillOfMaterialItem> AssetBillOfMaterialItems => Set<AssetBillOfMaterialItem>();
    public DbSet<TenantOnboardingSettings> TenantOnboardingSettings => Set<TenantOnboardingSettings>();
    public DbSet<TenantUserOnboardingProgress> TenantUserOnboardingProgress => Set<TenantUserOnboardingProgress>();
    public DbSet<AuditEvent> AuditEvents => Set<AuditEvent>();
    public DbSet<TenantMembership> TenantMemberships => Set<TenantMembership>();
    public DbSet<TenantMembershipRole> TenantMembershipRoles => Set<TenantMembershipRole>();
    public DbSet<TenantInvitation> TenantInvitations => Set<TenantInvitation>();
    public DbSet<WorkOrder> WorkOrders => Set<WorkOrder>();
    public DbSet<PreventiveMaintenancePlan> PreventiveMaintenancePlans => Set<PreventiveMaintenancePlan>();
    public DbSet<PreventiveMaintenanceOccurrence> PreventiveMaintenanceOccurrences => Set<PreventiveMaintenanceOccurrence>();
    public DbSet<WorkOrderStatusHistory> WorkOrderStatusHistories => Set<WorkOrderStatusHistory>();
    public DbSet<ControlledFormTemplate> ControlledFormTemplates => Set<ControlledFormTemplate>();
    public DbSet<FormSubmission> FormSubmissions => Set<FormSubmission>();
    public DbSet<AssetMeterReading> AssetMeterReadings => Set<AssetMeterReading>();
    public DbSet<FailureEvent> FailureEvents => Set<FailureEvent>();
    public DbSet<IdempotencyRecord> IdempotencyRecords => Set<IdempotencyRecord>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

        modelBuilder.Entity<Tenant>(entity =>
        {
            entity.ToTable("Tenants");
            entity.HasKey(x => x.Id);
            entity.Property(x => x.Code).HasMaxLength(40).IsRequired();
            entity.Property(x => x.Name).HasMaxLength(160).IsRequired();
            entity.HasIndex(x => x.Code).IsUnique();
        });

        modelBuilder.Entity<Site>(entity =>
        {
            entity.ToTable("Sites");
            entity.HasKey(x => x.Id);
            entity.HasAlternateKey(x => new { x.Id, x.TenantId });
            entity.Property(x => x.Code).HasMaxLength(40).IsRequired();
            entity.Property(x => x.Name).HasMaxLength(160).IsRequired();
            entity.Property(x => x.Description).HasMaxLength(1000);
            entity.Property(x => x.TimeZoneId).HasMaxLength(80).IsRequired();
            entity.Property(x => x.Version).IsConcurrencyToken();
            entity.HasIndex(x => new { x.TenantId, x.Code }).IsUnique();
            entity.HasOne<Tenant>()
                .WithMany()
                .HasForeignKey(x => x.TenantId)
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<AssetFamily>(entity =>
        {
            entity.ToTable("AssetFamilies");
            entity.HasKey(x => x.Id);
            entity.HasAlternateKey(x => new { x.Id, x.TenantId });
            entity.Property(x => x.Code).HasMaxLength(40).IsRequired();
            entity.Property(x => x.Name).HasMaxLength(160).IsRequired();
            entity.Property(x => x.Description).HasMaxLength(1000);
            entity.Property(x => x.Version).IsConcurrencyToken();
            entity.HasIndex(x => new { x.TenantId, x.Code }).IsUnique();
            entity.HasOne<Tenant>()
                .WithMany()
                .HasForeignKey(x => x.TenantId)
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<AssetType>(entity =>
        {
            entity.ToTable("AssetTypes");
            entity.HasKey(x => x.Id);
            entity.HasAlternateKey(x => new { x.Id, x.TenantId });
            entity.Property(x => x.Code).HasMaxLength(40).IsRequired();
            entity.Property(x => x.Name).HasMaxLength(160).IsRequired();
            entity.Property(x => x.Description).HasMaxLength(1000);
            entity.Property(x => x.SpecificationSchemaJson)
                .HasColumnType("jsonb")
                .IsRequired();
            entity.Property(x => x.Version).IsConcurrencyToken();
            entity.HasIndex(x => new { x.TenantId, x.AssetFamilyId, x.Code }).IsUnique();
            entity.HasOne<AssetFamily>()
                .WithMany()
                .HasForeignKey(x => new { x.AssetFamilyId, x.TenantId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId })
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<FunctionalLocation>(entity =>
        {
            entity.ToTable("FunctionalLocations");
            entity.HasKey(x => x.Id);
            entity.HasAlternateKey(x => new { x.Id, x.TenantId, x.SiteId });
            entity.Property(x => x.Code).HasMaxLength(40).IsRequired();
            entity.Property(x => x.Name).HasMaxLength(160).IsRequired();
            entity.Property(x => x.Description).HasMaxLength(1000);
            entity.Property(x => x.Version).IsConcurrencyToken();
            entity.HasIndex(x => new { x.SiteId, x.Code }).IsUnique();
            entity.HasOne<Site>()
                .WithMany()
                .HasForeignKey(x => new { x.SiteId, x.TenantId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasOne<FunctionalLocation>()
                .WithMany()
                .HasForeignKey(x => new { x.ParentLocationId, x.TenantId, x.SiteId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId, x.SiteId })
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<Asset>(entity =>
        {
            entity.ToTable("Assets");
            entity.HasKey(x => x.Id);
            entity.HasAlternateKey(x => new { x.Id, x.TenantId, x.SiteId });
            entity.Property(x => x.Code).HasMaxLength(40).IsRequired();
            entity.Property(x => x.TagNumber).HasMaxLength(80);
            entity.Property(x => x.Name).HasMaxLength(180).IsRequired();
            entity.Property(x => x.Description).HasMaxLength(2000);
            entity.Property(x => x.Manufacturer).HasMaxLength(160);
            entity.Property(x => x.Model).HasMaxLength(160);
            entity.Property(x => x.SerialNumber).HasMaxLength(120);
            entity.Property(x => x.Status).HasConversion<string>().HasMaxLength(32);
            entity.Property(x => x.Criticality).HasConversion<string>().HasMaxLength(32);
            entity.Property(x => x.SpecificationsJson).HasColumnType("jsonb").IsRequired();
            entity.Property(x => x.Version).IsConcurrencyToken();
            entity.HasIndex(x => new { x.TenantId, x.Code }).IsUnique();
            entity.HasIndex(x => new { x.SiteId, x.TagNumber })
                .IsUnique()
                .HasFilter("\"TagNumber\" IS NOT NULL");
            entity.HasOne<Site>()
                .WithMany()
                .HasForeignKey(x => new { x.SiteId, x.TenantId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasOne<AssetType>()
                .WithMany()
                .HasForeignKey(x => new { x.AssetTypeId, x.TenantId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasOne<FunctionalLocation>()
                .WithMany()
                .HasForeignKey(x => new { x.FunctionalLocationId, x.TenantId, x.SiteId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId, x.SiteId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasOne<Asset>()
                .WithMany()
                .HasForeignKey(x => new { x.ParentAssetId, x.TenantId, x.SiteId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId, x.SiteId })
                .OnDelete(DeleteBehavior.Restrict);
        });



        modelBuilder.Entity<TenantOnboardingSettings>(entity =>
        {
            entity.ToTable("TenantOnboardingSettings");
            entity.HasKey(x => x.TenantId);
            entity.Property(x => x.RequiredStepsJson).HasColumnType("jsonb").IsRequired();
            entity.Property(x => x.Version).IsConcurrencyToken();
            entity.HasOne<Tenant>().WithMany()
                .HasForeignKey(x => x.TenantId)
                .OnDelete(DeleteBehavior.Restrict);
        });


        modelBuilder.Entity<TenantUserOnboardingProgress>(entity =>
        {
            entity.ToTable("TenantUserOnboardingProgress");
            entity.HasKey(x => new { x.TenantId, x.UserId });
            entity.Property(x => x.CompletedStepsJson).HasColumnType("jsonb").IsRequired();
            entity.Property(x => x.Version).IsConcurrencyToken();
            entity.HasOne<Tenant>().WithMany()
                .HasForeignKey(x => x.TenantId)
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<AssetBillOfMaterialItem>(entity =>
        {
            entity.ToTable("AssetBillOfMaterialItems", table =>
            {
                table.HasCheckConstraint("CK_AssetBillOfMaterialItems_Quantity", "\"Quantity\" IS NULL OR \"Quantity\" > 0");
                table.HasCheckConstraint("CK_AssetBillOfMaterialItems_SortOrder", "\"SortOrder\" >= 0");
            });
            entity.HasKey(x => x.Id);
            entity.HasAlternateKey(x => new { x.Id, x.TenantId, x.AssetId });
            entity.Property(x => x.ReferenceSourceCode).HasMaxLength(100);
            entity.Property(x => x.PartNumber).HasMaxLength(80).IsRequired();
            entity.Property(x => x.Name).HasMaxLength(180).IsRequired();
            entity.Property(x => x.Description).HasMaxLength(1000);
            entity.Property(x => x.Quantity).HasPrecision(18, 6);
            entity.Property(x => x.Unit).HasMaxLength(24).IsRequired();
            entity.Property(x => x.Manufacturer).HasMaxLength(160);
            entity.Property(x => x.Model).HasMaxLength(120);
            entity.Property(x => x.Revision).HasMaxLength(80);
            entity.Property(x => x.ReferenceDocument).HasMaxLength(200);
            entity.Property(x => x.ManufacturerPartNumber).HasMaxLength(100);
            entity.Property(x => x.UsageLocation).HasMaxLength(240);
            entity.Property(x => x.Importance).HasMaxLength(40).IsRequired();
            entity.Property(x => x.ReplacementIntervalUnit).HasMaxLength(24);
            entity.Property(x => x.ReplacementCondition).HasMaxLength(1000);
            entity.Property(x => x.InventoryItemCode).HasMaxLength(80);
            entity.Property(x => x.VerificationStatus).HasMaxLength(40).IsRequired();
            entity.Property(x => x.EvidenceSource).HasMaxLength(160);
            entity.Property(x => x.Version).IsConcurrencyToken();
            entity.HasIndex(x => new { x.TenantId, x.AssetId, x.ReferenceSourceCode })
                .IsUnique()
                .HasFilter("\"ReferenceSourceCode\" IS NOT NULL");
            entity.HasIndex(x => new { x.TenantId, x.AssetId, x.SortOrder });
            entity.HasIndex(x => new { x.TenantId, x.PartNumber });
            entity.HasOne<Asset>().WithMany()
                .HasForeignKey(x => new { x.AssetId, x.TenantId, x.SiteId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId, x.SiteId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasOne<Asset>().WithMany()
                .HasForeignKey(x => new { x.LinkedAssetId, x.TenantId, x.SiteId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId, x.SiteId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasOne<AssetBillOfMaterialItem>().WithMany()
                .HasForeignKey(x => new { x.ParentItemId, x.TenantId, x.AssetId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId, x.AssetId })
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<TenantMembership>(entity =>
        {
            entity.ToTable("TenantMemberships");
            entity.HasKey(x => x.Id);
            entity.Property(x => x.DisplayName).HasMaxLength(160);
            entity.Property(x => x.Email).HasMaxLength(254);
            entity.Property(x => x.Version).IsConcurrencyToken();
            entity.HasIndex(x => new { x.TenantId, x.UserId }).IsUnique();
            entity.HasIndex(x => new { x.TenantId, x.Email })
                .IsUnique()
                .HasFilter("\"Email\" IS NOT NULL AND \"IsActive\" = TRUE");
            entity.HasIndex(x => new { x.UserId, x.IsActive });
            entity.HasOne<Tenant>()
                .WithMany()
                .HasForeignKey(x => x.TenantId)
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<TenantMembershipRole>(entity =>
        {
            entity.ToTable("TenantMembershipRoles", table =>
                table.HasCheckConstraint(
                    "CK_TenantMembershipRoles_RoleCode",
                    "\"RoleCode\" IN ('TenantAdmin', 'AssetManager', 'AssetViewer', 'MaintenancePlanner', 'Technician')"));
            entity.HasKey(x => new { x.MembershipId, x.RoleCode });
            entity.Property(x => x.RoleCode).HasMaxLength(40).IsRequired();
            entity.HasIndex(x => x.RoleCode);
            entity.HasOne<TenantMembership>()
                .WithMany()
                .HasForeignKey(x => x.MembershipId)
                .OnDelete(DeleteBehavior.Cascade);
        });

        modelBuilder.Entity<TenantInvitation>(entity =>
        {
            entity.ToTable("TenantInvitations");
            entity.HasKey(x => x.Id);
            entity.Property(x => x.Email).HasMaxLength(254).IsRequired();
            entity.Property(x => x.NormalizedEmail).HasMaxLength(254).IsRequired();
            entity.Property(x => x.DisplayName).HasMaxLength(160).IsRequired();
            entity.Property(x => x.TokenHash).HasMaxLength(64).IsRequired();
            entity.Property(x => x.RoleCodesJson).HasColumnType("jsonb").IsRequired();
            entity.HasIndex(x => x.TokenHash).IsUnique();
            entity.HasIndex(x => new { x.TenantId, x.NormalizedEmail })
                .IsUnique()
                .HasFilter("\"AcceptedAtUtc\" IS NULL AND \"RevokedAtUtc\" IS NULL");
            entity.HasIndex(x => new { x.TenantId, x.ExpiresAtUtc, x.AcceptedAtUtc });
            entity.HasOne<Tenant>()
                .WithMany()
                .HasForeignKey(x => x.TenantId)
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<WorkOrder>(entity =>
        {
            entity.ToTable("WorkOrders", table =>
            {
                table.HasCheckConstraint("CK_WorkOrders_Type", "\"WorkOrderType\" IN ('Corrective', 'Preventive', 'Inspection', 'Emergency')");
                table.HasCheckConstraint("CK_WorkOrders_Priority", "\"Priority\" IN ('Low', 'Medium', 'High', 'Critical')");
                table.HasCheckConstraint("CK_WorkOrders_Status", "\"Status\" IN ('Open', 'Assigned', 'InProgress', 'OnHold', 'Completed', 'Cancelled')");
                table.HasCheckConstraint("CK_WorkOrders_ActualDuration", "\"ActualDurationMinutes\" IS NULL OR \"ActualDurationMinutes\" >= 0");
            });
            entity.HasKey(x => x.Id);
            entity.HasAlternateKey(x => new { x.Id, x.TenantId });
            entity.Property(x => x.WorkOrderNumber).HasMaxLength(40).IsRequired();
            entity.Property(x => x.Title).HasMaxLength(180).IsRequired();
            entity.Property(x => x.Description).HasMaxLength(2000);
            entity.Property(x => x.WorkPerformed).HasColumnType("text");
            entity.Property(x => x.WorkOrderType).HasConversion<string>().HasMaxLength(32);
            entity.Property(x => x.Priority).HasConversion<string>().HasMaxLength(32);
            entity.Property(x => x.Status).HasConversion<string>().HasMaxLength(32);
            entity.Property(x => x.Version).IsConcurrencyToken();
            entity.HasIndex(x => new { x.TenantId, x.WorkOrderNumber }).IsUnique();
            entity.HasIndex(x => new { x.TenantId, x.SiteId, x.Status, x.CreatedAtUtc });
            entity.HasIndex(x => new { x.TenantId, x.AssignedToUserId, x.Status, x.DueAtUtc });
            entity.HasOne<Site>()
                .WithMany()
                .HasForeignKey(x => new { x.SiteId, x.TenantId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasOne<Asset>()
                .WithMany()
                .HasForeignKey(x => new { x.AssetId, x.TenantId, x.SiteId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId, x.SiteId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasOne<ControlledFormTemplate>().WithMany()
                .HasForeignKey(x => new { x.FormTemplateId, x.TenantId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasIndex(x => new { x.TenantId, x.FormTemplateId })
                .HasFilter("\"FormTemplateId\" IS NOT NULL");
            entity.HasOne<PreventiveMaintenancePlan>().WithMany()
                .HasForeignKey(x => new { x.PreventiveMaintenancePlanId, x.TenantId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasIndex(x => new { x.TenantId, x.PreventiveMaintenancePlanId })
                .HasFilter("\"PreventiveMaintenancePlanId\" IS NOT NULL");
        });

        modelBuilder.Entity<WorkOrderStatusHistory>(entity =>
        {
            entity.ToTable("WorkOrderStatusHistory");
            entity.HasKey(x => x.Id);
            entity.Property(x => x.FromStatus).HasConversion<string>().HasMaxLength(32);
            entity.Property(x => x.ToStatus).HasConversion<string>().HasMaxLength(32).IsRequired();
            entity.Property(x => x.Comment).HasMaxLength(1000);
            entity.HasIndex(x => new { x.TenantId, x.WorkOrderId, x.ChangedAtUtc });
            entity.HasOne<WorkOrder>()
                .WithMany()
                .HasForeignKey(x => new { x.WorkOrderId, x.TenantId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId })
                .OnDelete(DeleteBehavior.Cascade);
        });
        modelBuilder.Entity<IdempotencyRecord>(entity =>
        {
            entity.ToTable("IdempotencyRecords");
            entity.HasKey(x => x.Id);
            entity.Property(x => x.Key).HasMaxLength(128).IsRequired();
            entity.Property(x => x.RequestHash).HasMaxLength(64).IsFixedLength().IsRequired();
            entity.Property(x => x.ResponseContentType).HasMaxLength(256);
            entity.Property(x => x.ResponseLocation).HasMaxLength(2048);
            entity.Property(x => x.ResponseBody).HasColumnType("bytea");
            entity.HasIndex(x => new { x.TenantId, x.UserId, x.Key }).IsUnique();
            entity.HasIndex(x => x.ExpiresAtUtc);
            entity.HasOne<Tenant>()
                .WithMany()
                .HasForeignKey(x => x.TenantId)
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<AuditEvent>(entity =>
        {
            entity.ToTable("AuditEvents");
            entity.HasKey(x => x.Id);
            entity.Property(x => x.EntityType).HasMaxLength(80).IsRequired();
            entity.Property(x => x.Action).HasMaxLength(40).IsRequired();
            entity.Property(x => x.CorrelationId).HasMaxLength(100);
            entity.Property(x => x.DetailsJson).HasColumnType("jsonb").IsRequired();
            entity.HasIndex(x => new { x.TenantId, x.EntityType, x.EntityId, x.OccurredAtUtc });
            entity.HasOne<Tenant>()
                .WithMany()
                .HasForeignKey(x => x.TenantId)
                .OnDelete(DeleteBehavior.Restrict);
        });
        modelBuilder.Entity<PreventiveMaintenancePlan>(entity =>
        {
            entity.ToTable("PreventiveMaintenancePlans", table =>
            {
                table.HasCheckConstraint("CK_PreventiveMaintenancePlans_Frequency", "\"Frequency\" IN ('Days', 'Weeks', 'Months', 'Years')");
                table.HasCheckConstraint("CK_PreventiveMaintenancePlans_Interval", "\"IntervalValue\" BETWEEN 1 AND 365");
                table.HasCheckConstraint("CK_PreventiveMaintenancePlans_AnchorDay", "\"AnchorDayOfMonth\" BETWEEN 1 AND 31");
                table.HasCheckConstraint("CK_PreventiveMaintenancePlans_LeadTime", "\"LeadTimeDays\" BETWEEN 0 AND 365");
            });
            entity.HasKey(x => x.Id);
            entity.HasAlternateKey(x => new { x.Id, x.TenantId });
            entity.Property(x => x.Code).HasMaxLength(40).IsRequired();
            entity.Property(x => x.Title).HasMaxLength(160).IsRequired();
            entity.Property(x => x.Description).HasMaxLength(2000);
            entity.Property(x => x.Frequency).HasConversion<string>().HasMaxLength(16).IsRequired();
            entity.Property(x => x.AnchorDayOfMonth).IsRequired();
            entity.Property(x => x.AnchorIsMonthEnd).IsRequired();
            entity.Property(x => x.Version).IsConcurrencyToken();
            entity.HasIndex(x => new { x.TenantId, x.Code }).IsUnique();
            entity.HasIndex(x => new { x.TenantId, x.NextDueOn, x.IsActive });
            entity.HasOne<Tenant>().WithMany().HasForeignKey(x => x.TenantId).OnDelete(DeleteBehavior.Restrict);
            entity.HasOne<Asset>().WithMany()
                .HasForeignKey(x => new { x.AssetId, x.TenantId, x.SiteId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId, x.SiteId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasOne<ControlledFormTemplate>().WithMany()
                .HasForeignKey(x => new { x.FormTemplateId, x.TenantId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasIndex(x => new { x.TenantId, x.FormTemplateId })
                .HasFilter("\"FormTemplateId\" IS NOT NULL");
        });

        modelBuilder.Entity<PreventiveMaintenanceOccurrence>(entity =>
        {
            entity.ToTable("PreventiveMaintenanceOccurrences");
            entity.HasKey(x => x.Id);
            entity.HasIndex(x => new { x.PlanId, x.DueOn }).IsUnique();
            entity.HasIndex(x => x.WorkOrderId).IsUnique();
            entity.HasOne<PreventiveMaintenancePlan>().WithMany()
                .HasForeignKey(x => new { x.PlanId, x.TenantId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasOne<WorkOrder>().WithMany()
                .HasForeignKey(x => new { x.WorkOrderId, x.TenantId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId })
                .OnDelete(DeleteBehavior.Restrict);
        });
        modelBuilder.Entity<ControlledFormTemplate>(entity =>
        {
            entity.ToTable("ControlledFormTemplates");
            entity.HasKey(x => x.Id);
            entity.HasAlternateKey(x => new { x.Id, x.TenantId });
            entity.Property(x => x.Code).HasMaxLength(40).IsRequired();
            entity.Property(x => x.Title).HasMaxLength(160).IsRequired();
            entity.Property(x => x.Category).HasMaxLength(60).IsRequired();
            entity.Property(x => x.Description).HasMaxLength(1000);
            entity.Property(x => x.SchemaJson).HasColumnType("jsonb").IsRequired();
            entity.Property(x => x.Version).IsRequired();
            entity.HasIndex(x => new { x.TenantId, x.Code, x.Version }).IsUnique();
            entity.HasIndex(x => new { x.TenantId, x.IsActive, x.Code });
            entity.HasOne<Tenant>().WithMany()
                .HasForeignKey(x => x.TenantId)
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<FormSubmission>(entity =>
        {
            entity.ToTable("FormSubmissions");
            entity.HasKey(x => x.Id);
            entity.Property(x => x.TemplateCode).HasMaxLength(40).IsRequired();
            entity.Property(x => x.TemplateTitle).HasMaxLength(160).IsRequired();
            entity.Property(x => x.ValuesJson).HasColumnType("jsonb").IsRequired();
            entity.Property(x => x.SchemaSnapshotJson).HasColumnType("jsonb").IsRequired();
            entity.HasIndex(x => new { x.TenantId, x.SubmittedAtUtc });
            entity.HasIndex(x => new { x.TenantId, x.SiteId, x.SubmittedAtUtc });
            entity.HasIndex(x => new { x.TenantId, x.AssetId, x.SubmittedAtUtc });
            entity.HasOne<ControlledFormTemplate>().WithMany()
                .HasForeignKey(x => new { x.TemplateId, x.TenantId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasOne<Site>().WithMany()
                .HasForeignKey(x => new { x.SiteId, x.TenantId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasOne<Asset>().WithMany()
                .HasForeignKey(x => new { x.AssetId, x.TenantId, x.SiteId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId, x.SiteId })
                .OnDelete(DeleteBehavior.Restrict);
            entity.HasOne<WorkOrder>().WithMany()
                .HasForeignKey(x => new { x.WorkOrderId, x.TenantId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId })
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<AssetMeterReading>(entity =>
        {
            entity.ToTable("AssetMeterReadings");
            entity.HasKey(x => x.Id);
            entity.Property(x => x.MeterCode).HasMaxLength(40).IsRequired();
            entity.Property(x => x.UnitCode).HasMaxLength(24).IsRequired();
            entity.Property(x => x.Value).HasPrecision(24, 6);
            entity.Property(x => x.SourceCode).HasMaxLength(40);
            entity.Property(x => x.CounterResetReason).HasMaxLength(500);
            entity.Property(x => x.Version).IsConcurrencyToken();
            entity.HasIndex(x => new { x.TenantId, x.AssetId, x.MeterCode, x.ReadingAtUtc });
            entity.HasOne<Asset>()
                .WithMany()
                .HasForeignKey(x => new { x.AssetId, x.TenantId, x.SiteId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId, x.SiteId })
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<FailureEvent>(entity =>
        {
            entity.ToTable("FailureEvents");
            entity.HasKey(x => x.Id);
            entity.Property(x => x.FailureModeCode).HasMaxLength(40).IsRequired();
            entity.Property(x => x.CauseCode).HasMaxLength(40).IsRequired();
            entity.Property(x => x.ConsequenceCode).HasMaxLength(40).IsRequired();
            entity.Property(x => x.ActionTaken).HasMaxLength(2000).IsRequired();
            entity.Property(x => x.DowntimeCategory).HasMaxLength(32).IsRequired();
            entity.Property(x => x.OperatingHoursAtFailure).HasPrecision(18, 3);
            entity.Property(x => x.Version).IsConcurrencyToken();
            entity.HasIndex(x => new { x.TenantId, x.AssetId, x.StartedAtUtc });
            entity.HasIndex(x => new { x.TenantId, x.WorkOrderId });
            entity.HasOne<Asset>()
                .WithMany()
                .HasForeignKey(x => new { x.AssetId, x.TenantId, x.SiteId })
                .HasPrincipalKey(x => new { x.Id, x.TenantId, x.SiteId })
                .OnDelete(DeleteBehavior.Restrict);
        });

    }
}
