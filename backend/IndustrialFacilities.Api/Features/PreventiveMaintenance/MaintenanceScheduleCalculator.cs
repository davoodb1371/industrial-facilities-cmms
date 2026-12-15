using IndustrialFacilities.Api.Domain.Enums;

namespace IndustrialFacilities.Api.Features.PreventiveMaintenance;

public static class MaintenanceScheduleCalculator
{
    public static DateOnly NextDueDate(
        DateOnly currentDueDate,
        MaintenanceFrequency frequency,
        int intervalValue,
        int? anchorDayOfMonth = null,
        bool? anchorIsMonthEnd = null)
    {
        if (intervalValue is < 1 or > 365)
        {
            throw new ArgumentOutOfRangeException(nameof(intervalValue), "The interval must be between 1 and 365.");
        }

        if (frequency is MaintenanceFrequency.Days)
            return currentDueDate.AddDays(intervalValue);
        if (frequency is MaintenanceFrequency.Weeks)
            return currentDueDate.AddDays(checked(intervalValue * 7));
        if (frequency is not (MaintenanceFrequency.Months or MaintenanceFrequency.Years))
            throw new ArgumentOutOfRangeException(nameof(frequency), frequency, "Unsupported maintenance frequency.");

        var targetMonth = frequency == MaintenanceFrequency.Months
            ? currentDueDate.AddMonths(intervalValue)
            : currentDueDate.AddYears(intervalValue);
        var isMonthEnd = anchorIsMonthEnd ?? currentDueDate.Day == DateTime.DaysInMonth(currentDueDate.Year, currentDueDate.Month);
        var anchorDay = anchorDayOfMonth ?? currentDueDate.Day;
        if (anchorDay is < 1 or > 31)
            throw new ArgumentOutOfRangeException(nameof(anchorDayOfMonth), "Anchor day must be between 1 and 31.");

        var day = isMonthEnd
            ? DateTime.DaysInMonth(targetMonth.Year, targetMonth.Month)
            : Math.Min(anchorDay, DateTime.DaysInMonth(targetMonth.Year, targetMonth.Month));
        return new DateOnly(targetMonth.Year, targetMonth.Month, day);
    }
}