using IndustrialFacilities.Api.Domain.Enums;
using IndustrialFacilities.Api.Features.PreventiveMaintenance;
using Xunit;

namespace IndustrialFacilities.Api.Tests;

public sealed class PreventiveMaintenanceScheduleTests
{
    [Fact]
    public void Daily_frequency_adds_interval_days()
    {
        Assert.Equal(new DateOnly(2027, 1, 11), MaintenanceScheduleCalculator.NextDueDate(new DateOnly(2027, 1, 10), MaintenanceFrequency.Days, 1));
    }

    [Fact]
    public void Weekly_frequency_adds_seven_days_per_interval()
    {
        Assert.Equal(new DateOnly(2027, 1, 24), MaintenanceScheduleCalculator.NextDueDate(new DateOnly(2027, 1, 10), MaintenanceFrequency.Weeks, 2));
    }

    [Fact]
    public void Monthly_frequency_clamps_to_last_day_of_shorter_month()
    {
        Assert.Equal(new DateOnly(2027, 2, 28), MaintenanceScheduleCalculator.NextDueDate(new DateOnly(2027, 1, 31), MaintenanceFrequency.Months, 1));
    }

    [Fact]
    public void Monthly_frequency_preserves_day_when_possible()
    {
        Assert.Equal(new DateOnly(2027, 3, 31), MaintenanceScheduleCalculator.NextDueDate(new DateOnly(2027, 1, 31), MaintenanceFrequency.Months, 2));
    }

    [Fact]
    public void Yearly_frequency_handles_leap_day()
    {
        Assert.Equal(new DateOnly(2025, 2, 28), MaintenanceScheduleCalculator.NextDueDate(new DateOnly(2024, 2, 29), MaintenanceFrequency.Years, 1));
    }

    [Fact]
    public void Monthly_schedule_preserves_day_thirty_after_february_clamping()
    {
        var february = MaintenanceScheduleCalculator.NextDueDate(new DateOnly(2027, 1, 30), MaintenanceFrequency.Months, 1, 30, false);
        var march = MaintenanceScheduleCalculator.NextDueDate(february, MaintenanceFrequency.Months, 1, 30, false);
        Assert.Equal(new DateOnly(2027, 2, 28), february);
        Assert.Equal(new DateOnly(2027, 3, 30), march);
    }

    [Fact]
    public void Month_end_schedule_remains_at_month_end()
    {
        var february = MaintenanceScheduleCalculator.NextDueDate(new DateOnly(2027, 1, 31), MaintenanceFrequency.Months, 1, 31, true);
        var march = MaintenanceScheduleCalculator.NextDueDate(february, MaintenanceFrequency.Months, 1, 31, true);
        Assert.Equal(new DateOnly(2027, 2, 28), february);
        Assert.Equal(new DateOnly(2027, 3, 31), march);
    }

    [Fact]
    public void Leap_day_anchor_returns_on_next_leap_year()
    {
        var nextYear = MaintenanceScheduleCalculator.NextDueDate(new DateOnly(2024, 2, 29), MaintenanceFrequency.Years, 1, 29, false);
        var afterThat = MaintenanceScheduleCalculator.NextDueDate(nextYear, MaintenanceFrequency.Years, 3, 29, false);
        Assert.Equal(new DateOnly(2025, 2, 28), nextYear);
        Assert.Equal(new DateOnly(2028, 2, 29), afterThat);
    }

    [Fact]
    public void Zero_interval_is_rejected()
    {
        Assert.Throws<ArgumentOutOfRangeException>(() => MaintenanceScheduleCalculator.NextDueDate(new DateOnly(2027, 1, 1), MaintenanceFrequency.Days, 0));
    }

    [Fact]
    public void Interval_over_365_is_rejected()
    {
        Assert.Throws<ArgumentOutOfRangeException>(() => MaintenanceScheduleCalculator.NextDueDate(new DateOnly(2027, 1, 1), MaintenanceFrequency.Months, 366));
    }

    [Fact]
    public void Unknown_frequency_is_rejected()
    {
        Assert.Throws<ArgumentOutOfRangeException>(() => MaintenanceScheduleCalculator.NextDueDate(new DateOnly(2027, 1, 1), (MaintenanceFrequency)99, 1));
    }
}