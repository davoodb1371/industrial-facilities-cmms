using System.Text.Json;
using IndustrialFacilities.Api.Data;
using IndustrialFacilities.Api.Domain.Entities;
using IndustrialFacilities.Api.Domain.Enums;
using IndustrialFacilities.Api.Security;
using Microsoft.EntityFrameworkCore;

namespace IndustrialFacilities.Api.Features.Assets;

public static class AssetEngineeringProposalEndpoints
{
    private static readonly JsonSerializerOptions AuditOptions = new(JsonSerializerDefaults.Web);

    // Curated generic templates cover every equipment type in the DABERIA starter catalog.
    // These are engineering starting points, not OEM-specific bills of material.
    private static readonly IReadOnlyDictionary<string, EquipmentTemplate> Templates =
        new Dictionary<string, EquipmentTemplate>(StringComparer.OrdinalIgnoreCase)
        {
            [TemplateKey("ROT", "CENTRIFUGAL-PUMP")] = T("ROT-CENTRIFUGAL-PUMP-GEN-V1", "پمپ سانتریفیوژ",
                [
                    C("HYDRAULIC-END", "HYD", "ROT", "تجهیزات دوار", "PUMP-HYDRAULIC-END", "مجموعه هیدرولیکی پمپ", "Pump Hydraulic End", "مرز پوسته، پروانه و رینگ‌های سایشی با نقشه تجهیز تطبیق شود."),
                    C("ELECTRIC-MOTOR", "MTR", "ROT", "تجهیزات دوار", "ELECTRIC-MOTOR", "الکتروموتور", "Electric Motor", "وجود موتور مستقل و نوع محرک/کوپلینگ تأیید شود.", true),
                    C("COUPLING-DRIVE", "CPL", "ROT", "تجهیزات دوار", "PUMP-COUPLING-DRIVE", "مجموعه کوپلینگ و حفاظ", "Coupling and Guard", "نوع کوپلینگ و وجود حفاظ مستقل بازدید شود."),
                    C("BASEPLATE", "BAS", "ROT", "تجهیزات دوار", "PUMP-BASEPLATE", "شاسی و بیس‌پلیت", "Baseplate", "یکپارچگی شاسی با پمپ و محرک بررسی شود.")
                ],
                [
                    P("PUMP-MECH-SEAL", "مجموعه آب‌بند مکانیکی", "Mechanical Seal Set", "ست", "محفظه آب‌بند؛ نوع و ابعاد از پلاک/نقشه تأیید شود.", true),
                    P("PUMP-BEARING-KIT", "کیت یاتاقان پمپ", "Pump Bearing Kit", "ست", "یاتاقان‌های سمت محرک و غیرمحرک؛ تعداد واقعی تأیید شود.", true),
                    P("PUMP-IMPELLER", "پروانه پمپ", "Impeller", "عدد", "پروانه؛ جنس، قطر و شماره فنی وابسته به مدل است.", true),
                    P("PUMP-WEAR-RING", "رینگ سایشی", "Wear Ring", "ست", "رینگ‌های پوسته/پروانه در صورت وجود در طراحی.", false),
                    P("PUMP-COUPLING-ELEMENT", "المان انعطاف‌پذیر کوپلینگ", "Coupling Element", "عدد", "کوپلینگ؛ تیپ و ابعاد با سازنده تطبیق شود.", false, true),
                    P("PUMP-GASKET-KIT", "کیت واشر و گسکت پمپ", "Pump Gasket Kit", "ست", "فلنج‌ها و اتصالات بازشونده.", false, true)
                ]),
            [TemplateKey("ROT", "ELECTRIC-MOTOR")] = T("ROT-ELECTRIC-MOTOR-GEN-V1", "الکتروموتور",
                [
                    C("ACTIVE-PART", "ACT", "ROT", "تجهیزات دوار", "MOTOR-ACTIVE-PART", "مجموعه استاتور و روتور", "Stator and Rotor Assembly", "ساختار موتور و امکان تعمیرپذیری مجموعه با نقشه سازنده بررسی شود."),
                    C("BEARING-DE", "BDE", "ROT", "تجهیزات دوار", "MOTOR-DRIVE-END-BEARING", "مجموعه یاتاقان سمت محرک", "Drive End Bearing Assembly", "نوع و آرایش یاتاقان سمت محرک تأیید شود."),
                    C("BEARING-NDE", "BND", "ROT", "تجهیزات دوار", "MOTOR-NON-DRIVE-END-BEARING", "مجموعه یاتاقان سمت غیرمحرک", "Non-drive End Bearing Assembly", "نوع و آرایش یاتاقان سمت غیرمحرک تأیید شود."),
                    C("COOLING-ASSEMBLY", "CLG", "ROT", "تجهیزات دوار", "MOTOR-COOLING-ASSEMBLY", "مجموعه خنک‌کاری موتور", "Motor Cooling Assembly", "فن، پروانه یا مدار خنک‌کاری مطابق تیپ موتور بررسی شود."),
                    C("TERMINAL-BOX", "TRM", "ELECTRICAL", "تجهیزات برق", "MOTOR-TERMINAL-BOX", "جعبه ترمینال و اتصالات", "Terminal Box", "آرایش ترمینال و گلندها با پلاک و نقشه برق تأیید شود.")
                ],
                [
                    P("MOTOR-BEARING-KIT", "کیت بلبرینگ/رولبرینگ موتور", "Motor Bearing Kit", "ست", "یاتاقان‌های DE و NDE؛ شماره فنی از پلاک یاتاقان تأیید شود.", true),
                    P("MOTOR-GREASE", "گریس یاتاقان موتور", "Motor Bearing Grease", "کیلوگرم", "فقط گریس سازگار با توصیه سازنده و کلاس دمایی موتور.", false, true),
                    P("MOTOR-COOLING-FAN", "پروانه خنک‌کاری موتور", "Motor Cooling Fan", "عدد", "در صورت وجود فن مستقل روی شفت.", false),
                    P("MOTOR-TERMINAL-GASKET", "گسکت جعبه ترمینال", "Terminal Box Gasket", "عدد", "درپوش جعبه ترمینال.", false, true),
                    P("MOTOR-SEAL-KIT", "کیت آب‌بندی و گردگیر", "Motor Seal Kit", "ست", "آب‌بندهای شفت و ورودی کابل در صورت وجود.", false, true)
                ]),
            [TemplateKey("ROT", "GEARBOX")] = T("ROT-GEARBOX-GEN-V1", "گیربکس صنعتی",
                [
                    C("GEAR-TRAIN", "GTR", "ROT", "تجهیزات دوار", "GEARBOX-GEAR-TRAIN", "مجموعه چرخ‌دنده‌ها", "Gear Train", "آرایش و تعداد طبقات با نقشه سازنده تطبیق شود."),
                    C("INPUT-SHAFT", "INP", "ROT", "تجهیزات دوار", "GEARBOX-INPUT-SHAFT", "مجموعه شفت ورودی", "Input Shaft Assembly", "نوع کوپلینگ و یاتاقان ورودی تأیید شود."),
                    C("OUTPUT-SHAFT", "OUT", "ROT", "تجهیزات دوار", "GEARBOX-OUTPUT-SHAFT", "مجموعه شفت خروجی", "Output Shaft Assembly", "آرایش خروجی و بارهای شعاعی/محوری بررسی شود."),
                    C("LUBE-SYSTEM", "LUB", "ROT", "تجهیزات دوار", "GEARBOX-LUBRICATION-SYSTEM", "سامانه روانکاری", "Lubrication System", "روانکاری پاششی، اجباری یا گریسی بودن تأیید شود.")
                ],
                [
                    P("GEARBOX-OIL", "روغن گیربکس", "Gearbox Oil", "لیتر", "گرید، ویسکوزیته و حجم فقط از پلاک/دستورالعمل OEM.", false, true),
                    P("GEARBOX-BEARING-KIT", "کیت یاتاقان گیربکس", "Gearbox Bearing Kit", "ست", "شماره فنی هر موقعیت از نقشه قطعات تأیید شود.", true),
                    P("GEARBOX-SEAL-KIT", "کیت کاسه‌نمد و آب‌بند", "Gearbox Seal Kit", "ست", "شفت‌های ورودی و خروجی.", false, true),
                    P("GEARBOX-BREATHER", "هواکش/فیلتر تنفسی روغن", "Oil Breather", "عدد", "درپوش تنفسی پوسته گیربکس.", false),
                    P("GEARBOX-GEAR-SET", "ست چرخ‌دنده", "Gear Set", "ست", "نسبت تبدیل و هندسه دنده باید از سازنده تأیید شود.", true)
                ]),
            [TemplateKey("ROT", "INDUSTRIAL-FAN")] = T("ROT-INDUSTRIAL-FAN-GEN-V1", "فن صنعتی",
                [
                    C("IMPELLER-ROTOR", "IMP", "ROT", "تجهیزات دوار", "FAN-IMPELLER-ROTOR", "مجموعه پروانه و روتور", "Impeller and Rotor", "نوع پروانه، جهت دوران و بالانس تأیید شود."),
                    C("FAN-CASING", "CAS", "ROT", "تجهیزات دوار", "FAN-CASING", "پوسته و حلزونی فن", "Fan Casing", "آرایش پوسته و دمپرها با نقشه نصب تطبیق شود."),
                    C("FAN-DRIVE", "DRV", "ROT", "تجهیزات دوار", "FAN-DRIVE-ASSEMBLY", "مجموعه انتقال قدرت", "Drive Assembly", "تسمه‌ای یا کوپل مستقیم بودن محرک تأیید شود."),
                    C("ELECTRIC-MOTOR", "MTR", "ROT", "تجهیزات دوار", "ELECTRIC-MOTOR", "الکتروموتور فن", "Fan Electric Motor", "وجود موتور مستقل و مشخصات پلاک بررسی شود.", true)
                ],
                [
                    P("FAN-BEARING-KIT", "کیت یاتاقان فن", "Fan Bearing Kit", "ست", "مجموعه یاتاقان‌های شفت فن.", true),
                    P("FAN-BELT-SET", "ست تسمه انتقال قدرت", "Drive Belt Set", "ست", "فقط در فن‌های تسمه‌ای؛ پروفیل و طول تأیید شود.", false, true),
                    P("FAN-COUPLING-ELEMENT", "المان کوپلینگ فن", "Fan Coupling Element", "عدد", "در مدل‌های کوپل مستقیم.", false, true),
                    P("FAN-IMPELLER", "پروانه فن", "Fan Impeller", "عدد", "جنس، قطر و کلاس بالانس از سازنده تأیید شود.", true),
                    P("FAN-SEAL-KIT", "کیت آب‌بندی محور فن", "Fan Shaft Seal Kit", "ست", "در صورت وجود آب‌بند در طراحی.", false, true)
                ]),
            [TemplateKey("AIR", "SCREW-COMPRESSOR")] = T("AIR-SCREW-COMPRESSOR-GENERIC-V1", "کمپرسور اسکرو",
                [
                    C("AIR-END", "AE", "AIR", "سامانه هوای فشرده", "COMPRESSOR-AIR-END", "واحد هواساز", "Air End", "مرز مجموعه با نقشه و پلاک تجهیز تطبیق داده شود."),
                    C("ELECTRIC-MOTOR", "MTR", "ROT", "تجهیزات دوار", "ELECTRIC-MOTOR", "الکتروموتور", "Electric Motor", "وجود موتور مستقل و نوع کوپلینگ تأیید شود.", true),
                    C("COOLING-SYSTEM", "CLG", "AIR", "سامانه هوای فشرده", "COMPRESSOR-COOLING-SYSTEM", "سیستم خنک‌کاری", "Oil / Air Cooler", "آرایش خنک‌کاری و مستقل یا یکپارچه بودن آن تأیید شود."),
                    C("SEPARATOR-VESSEL", "SEP", "AIR", "سامانه هوای فشرده", "COMPRESSOR-SEPARATOR-VESSEL", "مخزن سپراتور", "Separator Vessel", "مرز تجهیز مستقل با نقشه و پلاک مخزن تأیید شود."),
                    C("CONTROL-PANEL", "CTL", "ELECTRICAL", "تجهیزات برق", "COMPRESSOR-CONTROL-PANEL", "تابلو برق و کنترل", "Control Panel", "استقلال تابلو از پکیج با آرایش واقعی تأیید شود.")
                ],
                [
                    P("AIR-FILTER-INLET", "فیلتر هوای ورودی", "Inlet Air Filter", "عدد", "مسیر ورودی هوا؛ محل دقیق بررسی شود.", true),
                    P("OIL-FILTER", "فیلتر روغن", "Oil Filter", "عدد", "مدار روغن؛ تعداد واقعی تأیید شود.", true),
                    P("SEPARATOR-ELEMENT", "المنت سپراتور", "Separator Element", "عدد", "سازگاری با مخزن و مدل تأیید شود.", true),
                    P("COMPRESSOR-OIL", "روغن کمپرسور", "Compressor Oil", "لیتر", "گرید و ظرفیت فقط از OEM تکمیل شود.", false, true),
                    P("SEAL-KIT", "کیت آب‌بندی", "Seal Kit", "ست", "محل مصرف و ابعاد وابسته به مدل است.", false, true),
                    P("BEARING-KIT", "کیت یاتاقان", "Bearing Kit", "ست", "محل مصرف و شماره فنی وابسته به مدل است.", true)
                ]),
            [TemplateKey("AIR", "RECIPROCATING-COMPRESSOR")] = T("AIR-RECIPROCATING-COMPRESSOR-GEN-V1", "کمپرسور پیستونی",
                [
                    C("CRANKCASE", "CRK", "AIR", "سامانه هوای فشرده", "RECIP-COMPRESSOR-CRANKCASE", "کارتر و میل‌لنگ", "Crankcase and Crankshaft", "تعداد سیلندرها و آرایش میل‌لنگ از نقشه سازنده تأیید شود."),
                    C("CYLINDER-ASSEMBLY", "CYL", "AIR", "سامانه هوای فشرده", "RECIP-COMPRESSOR-CYLINDER", "مجموعه سیلندر و پیستون", "Cylinder and Piston Assembly", "تعداد مراحل و قطر سیلندرها با پلاک تطبیق شود."),
                    C("ELECTRIC-MOTOR", "MTR", "ROT", "تجهیزات دوار", "ELECTRIC-MOTOR", "الکتروموتور محرک", "Driver Motor", "نوع محرک و انتقال قدرت تأیید شود.", true),
                    C("LUBRICATION-SYSTEM", "LUB", "AIR", "سامانه هوای فشرده", "RECIP-COMPRESSOR-LUBRICATION", "سامانه روانکاری", "Lubrication System", "روانکاری سیلندر و کارتر تفکیک و تأیید شود."),
                    C("COOLING-SYSTEM", "CLG", "AIR", "سامانه هوای فشرده", "RECIP-COMPRESSOR-COOLING", "سامانه خنک‌کاری", "Cooling System", "خنک‌کاری هوا/آب و بین‌مرحله‌ای بررسی شود.")
                ],
                [
                    P("RECIP-VALVE-KIT", "کیت شیر مکش و دهش", "Suction and Discharge Valve Kit", "ست", "برای هر سیلندر/مرحله مطابق نقشه قطعات.", true),
                    P("RECIP-PISTON-RINGS", "رینگ‌های پیستون", "Piston Ring Set", "ست", "جنس و ابعاد وابسته به سیلندر و مدل.", true),
                    P("RECIP-ROD-PACKING", "کیت پکینگ میله", "Rod Packing Kit", "ست", "در کمپرسورهای دارای کراس‌هد/میله پیستون.", true),
                    P("RECIP-OIL-FILTER", "فیلتر روغن", "Oil Filter", "عدد", "مدار روانکاری کارتر.", true, true),
                    P("RECIP-COMP-OIL", "روغن کمپرسور", "Compressor Oil", "لیتر", "گرید و حجم فقط طبق دستورالعمل OEM.", false, true),
                    P("RECIP-GASKET-KIT", "کیت واشر سیلندر و سرسیلندر", "Cylinder Gasket Kit", "ست", "فلنج‌ها و اتصالات بازشونده.", false, true)
                ]),
            [TemplateKey("AIR", "CENTRIFUGAL-COMPRESSOR")] = T("AIR-CENTRIFUGAL-COMPRESSOR-GEN-V1", "کمپرسور سانتریفیوژ",
                [
                    C("ROTOR-ASSEMBLY", "ROT", "AIR", "سامانه هوای فشرده", "CENT-COMPRESSOR-ROTOR", "مجموعه روتور و پروانه‌ها", "Rotor and Impellers", "تعداد طبقات و آرایش پروانه‌ها از نقشه OEM تأیید شود."),
                    C("GEARBOX", "GBX", "ROT", "تجهیزات دوار", "GEARBOX", "گیربکس افزاینده دور", "Speed Increasing Gearbox", "وجود گیربکس و نسبت تبدیل در این مدل بررسی شود."),
                    C("BEARING-SEAL-SYSTEM", "BRS", "AIR", "سامانه هوای فشرده", "CENT-COMPRESSOR-BEARING-SEAL", "سامانه یاتاقان و آب‌بند", "Bearing and Seal System", "آب‌بند خشک/روغنی و آرایش یاتاقان با مدارک سازنده تأیید شود."),
                    C("LUBE-OIL-SYSTEM", "LUB", "AIR", "سامانه هوای فشرده", "CENT-COMPRESSOR-LUBE-SYSTEM", "پکیج روغن‌کاری", "Lube Oil System", "مخزن، پمپ، خنک‌کن و فیلترهای موجود بررسی شود."),
                    C("DRIVER", "DRV", "ROT", "تجهیزات دوار", "CENT-COMPRESSOR-DRIVER", "محرک اصلی", "Main Driver", "الکتروموتور یا توربین بودن محرک تأیید شود.")
                ],
                [
                    P("CENT-INLET-FILTER", "فیلتر هوای ورودی", "Inlet Air Filter", "عدد", "فیلتر ورودی کمپرسور.", true, true),
                    P("CENT-BEARING-KIT", "کیت یاتاقان", "Bearing Kit", "ست", "نوع و شماره فنی وابسته به سرعت و طراحی.", true),
                    P("CENT-SEAL-CARTRIDGE", "کارتریج آب‌بند شفت", "Shaft Seal Cartridge", "عدد", "نوع Dry Gas Seal یا آب‌بند دیگر باید از OEM تأیید شود.", true),
                    P("CENT-OIL-FILTER", "فیلتر روغن", "Lube Oil Filter", "عدد", "پکیج روانکاری در صورت وجود.", true, true),
                    P("CENT-COMP-OIL", "روغن توربین/کمپرسور", "Lube Oil", "لیتر", "گرید و حجم فقط از مدارک سازنده.", false, true),
                    P("CENT-GASKET-KIT", "کیت گسکت", "Gasket Kit", "ست", "اتصالات بازشونده و پوسته.", false, true)
                ]),
            [TemplateKey("AIR", "AIR-DRYER")] = T("AIR-DRYER-GEN-V1", "درایر هوای فشرده",
                [
                    C("DRYING-UNIT", "DRY", "AIR", "سامانه هوای فشرده", "AIR-DRYER-DRYING-UNIT", "واحد خشک‌کن", "Drying Unit", "جذبی یا تبریدی بودن فناوری و اجزای داخلی تأیید شود."),
                    C("PRE-FILTER", "PRE", "AIR", "سامانه هوای فشرده", "AIR-DRYER-PRE-FILTER", "فیلتر پیشین", "Pre-filter", "وجود و کلاس فیلتراسیون از نقشه خط تأیید شود."),
                    C("POST-FILTER", "PST", "AIR", "سامانه هوای فشرده", "AIR-DRYER-POST-FILTER", "فیلتر پسین", "After-filter", "وجود فیلتر خروجی با آرایش واقعی تطبیق شود."),
                    C("DRAIN-CONTROL", "DRN", "AIR", "سامانه هوای فشرده", "AIR-DRYER-DRAIN-CONTROL", "سامانه تخلیه کندانس", "Condensate Drain System", "تخلیه اتوماتیک/زمانی/شناوری بررسی شود.")
                ],
                [
                    P("DRYER-FILTER-ELEMENT", "المنت فیلتر درایر", "Filter Element", "عدد", "پیش‌فیلتر و پس‌فیلتر؛ کلاس دقیق تأیید شود.", true, true),
                    P("DRYER-DESICCANT", "جاذب رطوبت", "Desiccant", "کیلوگرم", "فقط برای درایر جذبی؛ نوع و حجم از سازنده.", false, true),
                    P("DRYER-DRAIN-VALVE", "شیر تخلیه کندانس", "Condensate Drain Valve", "عدد", "نوع و اتصال شیر با مدل تطبیق شود.", false),
                    P("DRYER-REFRIGERANT-FILTER", "فیلتر مدار تبرید", "Refrigerant Filter Drier", "عدد", "فقط برای درایر تبریدی.", false, true),
                    P("DRYER-GASKET-KIT", "کیت گسکت و آب‌بند", "Gasket and Seal Kit", "ست", "درپوش فیلتر و اتصالات سرویس.", false, true)
                ]),
            [TemplateKey("AIR", "AIR-RECEIVER")] = T("AIR-RECEIVER-GEN-V1", "مخزن هوای فشرده",
                [
                    C("RECEIVER-VESSEL", "VES", "PRESSURE-EQUIPMENT", "تجهیزات تحت فشار", "AIR-RECEIVER-VESSEL", "بدنه مخزن و عدسی‌ها", "Receiver Vessel", "پلاک، کد طراحی، حجم و فشار طراحی کنترل شود."),
                    C("SAFETY-RELIEF", "PSV", "PRESSURE-EQUIPMENT", "تجهیزات تحت فشار", "AIR-RECEIVER-SAFETY-RELIEF", "مجموعه حفاظت فشار", "Pressure Safety Assembly", "تنظیم و ظرفیت شیر اطمینان باید مستند و تأیید شود."),
                    C("DRAIN-ASSEMBLY", "DRN", "AIR", "سامانه هوای فشرده", "AIR-RECEIVER-DRAIN", "مجموعه تخلیه آب و کندانس", "Drain Assembly", "شیر تخلیه دستی/اتوماتیک و مسیر تخلیه بررسی شود."),
                    C("INSTRUMENTATION", "INS", "AIR", "سامانه هوای فشرده", "AIR-RECEIVER-INSTRUMENTS", "ابزار دقیق مخزن", "Receiver Instrumentation", "گیج فشار و اتصالات ابزار دقیق با مدارک تأیید شود.")
                ],
                [
                    P("RECEIVER-PSV", "شیر اطمینان مخزن", "Pressure Safety Valve", "عدد", "تنظیم، ظرفیت و گواهی تست از مدارک معتبر.", true),
                    P("RECEIVER-DRAIN-VALVE", "شیر تخلیه مخزن", "Drain Valve", "عدد", "سایز و کلاس فشاری متناسب با مخزن.", false),
                    P("RECEIVER-PRESSURE-GAUGE", "گیج فشار", "Pressure Gauge", "عدد", "رنج و کلاس دقت مطابق محدوده کاری.", false),
                    P("RECEIVER-MANWAY-GASKET", "گسکت دریچه بازدید", "Manway Gasket", "عدد", "در صورت وجود دریچه بازدید.", false, true),
                    P("RECEIVER-CORROSION-KIT", "اقلام پایش خوردگی", "Corrosion Monitoring Items", "ست", "در صورت پیش‌بینی در برنامه بازرسی مخزن.", false, true)
                ]),
            [TemplateKey("AIR", "LINE-FILTER")] = T("AIR-LINE-FILTER-GEN-V1", "فیلتر خط هوای فشرده",
                [
                    C("FILTER-HOUSING", "HSG", "AIR", "سامانه هوای فشرده", "LINE-FILTER-HOUSING", "هوزینگ فیلتر", "Filter Housing", "کلاس فشار و جهت جریان روی بدنه کنترل شود."),
                    C("FILTER-ELEMENT", "ELM", "AIR", "سامانه هوای فشرده", "LINE-FILTER-ELEMENT", "مجموعه المنت", "Filter Element Assembly", "گرید فیلتراسیون و افت فشار مجاز تأیید شود."),
                    C("DIFFERENTIAL-INDICATOR", "DPI", "AIR", "سامانه هوای فشرده", "LINE-FILTER-DP-INDICATOR", "نشان‌دهنده اختلاف فشار", "Differential Pressure Indicator", "نشانگر مکانیکی/الکترونیکی طبق تجهیز موجود."),
                    C("AUTO-DRAIN", "DRN", "AIR", "سامانه هوای فشرده", "LINE-FILTER-AUTO-DRAIN", "تخلیه‌کننده اتوماتیک", "Automatic Drain", "وجود و فناوری تخلیه‌کننده بررسی شود.")
                ],
                [
                    P("LINE-FILTER-ELEMENT", "المنت فیلتر خط", "Line Filter Element", "عدد", "کلاس ذرات/روغن و سایز از پلاک تأیید شود.", true, true),
                    P("LINE-FILTER-GASKET", "کیت گسکت هوزینگ", "Housing Gasket Kit", "ست", "درپوش هوزینگ و اتصالات.", false, true),
                    P("LINE-FILTER-DP-GAUGE", "گیج اختلاف فشار", "Differential Pressure Gauge", "عدد", "در صورت نصب روی مدل.", false),
                    P("LINE-FILTER-DRAIN", "شیر تخلیه فیلتر", "Filter Drain", "عدد", "نوع و اتصال درین تأیید شود.", false, true)
                ]),
            [TemplateKey("THERMAL-UTILITIES", "STEAM-BOILER")] = T("THERMAL-STEAM-BOILER-GEN-V1", "دیگ بخار",
                [
                    C("PRESSURE-BODY", "BDY", "PRESSURE-EQUIPMENT", "تجهیزات تحت فشار", "BOILER-PRESSURE-BODY", "بدنه تحت فشار و کوره", "Pressure Body and Furnace", "فایرتیوب/واترتیوب و مرزهای فشار از پلاک تأیید شود."),
                    C("BURNER", "BRN", "THERMAL-UTILITIES", "تجهیزات حرارتی", "BOILER-BURNER", "مشعل و قطار سوخت", "Burner and Fuel Train", "نوع سوخت، ظرفیت و آرایش ایمنی بررسی شود."),
                    C("FEEDWATER-SYSTEM", "FWD", "THERMAL-UTILITIES", "تجهیزات حرارتی", "BOILER-FEEDWATER-SYSTEM", "سامانه تغذیه آب", "Feedwater System", "پمپ، کنترل سطح و آماده‌سازی آب تأیید شود."),
                    C("COMBUSTION-CONTROL", "CTL", "ELECTRICAL", "تجهیزات برق", "BOILER-COMBUSTION-CONTROL", "کنترل احتراق و حفاظت", "Combustion Control and Safeguards", "اینترلاک‌ها و تجهیزات ایمنی با مدارک مصوب بررسی شوند."),
                    C("BLOWDOWN-SYSTEM", "BLD", "THERMAL-UTILITIES", "تجهیزات حرارتی", "BOILER-BLOWDOWN-SYSTEM", "سامانه بلودان", "Blowdown System", "بلودان سطحی/ته‌دیگ و مخزن فلش بررسی شود.")
                ],
                [
                    P("BOILER-BURNER-NOZZLE", "نازل مشعل", "Burner Nozzle", "عدد", "تیپ و ظرفیت از سازنده مشعل تأیید شود.", false, true),
                    P("BOILER-REFRACTORY-KIT", "مواد نسوز و عایق", "Refractory Kit", "ست", "فقط بخش‌های دارای نسوز در طراحی.", false, true),
                    P("BOILER-LEVEL-GAUGE", "شیشه/نشانگر سطح آب", "Water Level Gauge", "عدد", "نوع و فشار کاری از مدارک دیگ.", true),
                    P("BOILER-SAFETY-VALVE", "شیر اطمینان دیگ", "Boiler Safety Valve", "عدد", "ظرفیت و تنظیم فقط مطابق کد و گواهی معتبر.", true),
                    P("BOILER-GASKET-KIT", "کیت گسکت دریچه‌ها", "Boiler Gasket Kit", "ست", "منهول، هند‌هول و اتصالات بازشونده.", false, true),
                    P("BOILER-WATER-CHEM", "مواد شیمیایی تصفیه آب", "Boiler Water Treatment Chemicals", "کیلوگرم", "نوع و دوز باید با آنالیز آب و برنامه شیمیایی تعیین شود.", false, true)
                ]),
            [TemplateKey("THERMAL-UTILITIES", "CHILLER")] = T("THERMAL-CHILLER-GEN-V1", "چیلر",
                [
                    C("COMPRESSOR-PACKAGE", "CMP", "THERMAL-UTILITIES", "تجهیزات حرارتی", "CHILLER-COMPRESSOR", "پکیج کمپرسور", "Compressor Package", "اسکرال/اسکرو/سانتریفیوژ بودن و تعداد مدارها تأیید شود."),
                    C("EVAPORATOR", "EVP", "THERMAL-UTILITIES", "تجهیزات حرارتی", "CHILLER-EVAPORATOR", "اواپراتور", "Evaporator", "نوع پوسته‌ولوله/صفحه‌ای و مدار آب تطبیق شود."),
                    C("CONDENSER", "CND", "THERMAL-UTILITIES", "تجهیزات حرارتی", "CHILLER-CONDENSER", "کندانسور", "Condenser", "هواخنک یا آب‌خنک بودن و مدار مربوطه تأیید شود."),
                    C("REFRIGERANT-CONTROL", "EXP", "THERMAL-UTILITIES", "تجهیزات حرارتی", "CHILLER-REFRIGERANT-CONTROL", "شیر انبساط و مدار مبرد", "Expansion and Refrigerant Circuit", "نوع شیر و تجهیزات کنترلی مدار تأیید شود."),
                    C("CHILLER-CONTROLS", "CTL", "ELECTRICAL", "تجهیزات برق", "CHILLER-CONTROL-PANEL", "تابلو کنترل چیلر", "Chiller Control Panel", "کنترلر، سنسورها و حفاظت‌ها با نقشه برق تطبیق شوند.")
                ],
                [
                    P("CHILLER-FILTER-DRIER", "فیلتر درایر مدار مبرد", "Refrigerant Filter Drier", "عدد", "سایز و نوع مبرد از پلاک تأیید شود.", false, true),
                    P("CHILLER-REFRIGERANT", "مبرد", "Refrigerant", "کیلوگرم", "نوع و مقدار فقط از پلاک و مدارک شارژ.", false, true),
                    P("CHILLER-COMP-OIL", "روغن کمپرسور چیلر", "Chiller Compressor Oil", "لیتر", "گرید سازگار با مبرد و کمپرسور تأیید شود.", false, true),
                    P("CHILLER-GASKET-KIT", "کیت گسکت مبدل‌ها", "Heat Exchanger Gasket Kit", "ست", "در چیلرهای دارای اتصالات گسکتی.", false, true),
                    P("CHILLER-SENSOR-KIT", "کیت سنسور و ترموستات", "Sensor and Thermostat Kit", "ست", "نوع و رنج سنسورها از نقشه کنترل تأیید شود.", false)
                ]),
            [TemplateKey("THERMAL-UTILITIES", "COOLING-TOWER")] = T("THERMAL-COOLING-TOWER-GEN-V1", "برج خنک‌کننده",
                [
                    C("FAN-DRIVE", "DRV", "ROT", "تجهیزات دوار", "TOWER-FAN-DRIVE", "مجموعه فن و محرک", "Fan and Drive Assembly", "آرایش تسمه‌ای/گیربکسی و تعداد فن‌ها تأیید شود."),
                    C("FILL-PACK", "FIL", "THERMAL-UTILITIES", "تجهیزات حرارتی", "TOWER-FILL-PACK", "پکینگ انتقال حرارت", "Fill Pack", "نوع و حجم پکینگ از سازنده برج بررسی شود."),
                    C("WATER-DISTRIBUTION", "WDS", "THERMAL-UTILITIES", "تجهیزات حرارتی", "TOWER-WATER-DISTRIBUTION", "سامانه توزیع آب", "Water Distribution System", "نازل‌ها، لوله‌ها و بازوهای توزیع بازدید شوند."),
                    C("BASIN-STRUCTURE", "BAS", "THERMAL-UTILITIES", "تجهیزات حرارتی", "TOWER-BASIN-STRUCTURE", "حوضچه و سازه برج", "Basin and Structure", "جنس حوضچه، ساپورت‌ها و خوردگی بررسی شود."),
                    C("DRIFT-ELIMINATOR", "DRF", "THERMAL-UTILITIES", "تجهیزات حرارتی", "TOWER-DRIFT-ELIMINATOR", "قطره‌گیر", "Drift Eliminator", "نوع و وضعیت نصب قطره‌گیر تأیید شود.")
                ],
                [
                    P("TOWER-BELT-SET", "ست تسمه فن", "Fan Belt Set", "ست", "فقط در برج‌های تسمه‌ای.", false, true),
                    P("TOWER-BEARING-KIT", "کیت یاتاقان فن", "Fan Bearing Kit", "ست", "یاتاقان شفت فن/گیربکس.", true),
                    P("TOWER-FILL-MEDIA", "مدیای پکینگ", "Fill Media", "مترمکعب", "جنس و حجم از سازنده برج.", false, true),
                    P("TOWER-SPRAY-NOZZLE", "نازل پاشش آب", "Water Spray Nozzle", "عدد", "نوع و تعداد واقعی از نقشه توزیع.", false),
                    P("TOWER-DRIFT-ELIMINATOR", "قطره‌گیر", "Drift Eliminator", "مترمربع", "مدل و سطح از مدارک سازنده.", false, true)
                ]),
            [TemplateKey("THERMAL-UTILITIES", "HEAT-EXCHANGER")] = T("THERMAL-HEAT-EXCHANGER-GEN-V1", "مبدل حرارتی",
                [
                    C("SHELL-CHANNEL", "SHL", "THERMAL-UTILITIES", "تجهیزات حرارتی", "HX-SHELL-CHANNEL", "پوسته و کانال مبدل", "Shell and Channel", "نوع مبدل پوسته‌ولوله/صفحه‌ای/هواخنک تأیید شود."),
                    C("TUBE-BUNDLE", "TUB", "THERMAL-UTILITIES", "تجهیزات حرارتی", "HX-TUBE-BUNDLE", "باندل لوله‌ها/صفحات", "Tube Bundle or Plate Pack", "ساختار داخلی و تعداد پاس‌ها از نقشه تأیید شود."),
                    C("HEAD-COVERS", "HED", "THERMAL-UTILITIES", "تجهیزات حرارتی", "HX-HEAD-COVERS", "هد و درپوش‌ها", "Heads and Covers", "مرزهای بازشونده و نوع اتصال بررسی شود."),
                    C("SUPPORTS", "SUP", "THERMAL-UTILITIES", "تجهیزات حرارتی", "HX-SUPPORTS", "ساپورت و شاسی مبدل", "Supports and Frame", "ساپورت‌ها و نقاط انبساط حرارتی تأیید شود.")
                ],
                [
                    P("HX-GASKET-KIT", "کیت گسکت مبدل", "Heat Exchanger Gasket Kit", "ست", "جنس و ابعاد با سیال و دما سازگار باشد.", true, true),
                    P("HX-TUBE-SET", "لوله‌های یدکی مبدل", "Heat Exchanger Tube Set", "ست", "جنس، قطر و ضخامت از نقشه سازنده.", true),
                    P("HX-TUBE-PLUG", "پلاگ مسدودکننده لوله", "Tube Plug", "عدد", "فقط برای تعمیرات مجاز و طبق روش تأییدشده.", false, true),
                    P("HX-BOLTING-KIT", "کیت پیچ و مهره اتصال", "Bolting Kit", "ست", "گرید و پوشش طبق مشخصات طراحی.", false, true),
                    P("HX-ANODE", "آند فداشونده", "Sacrificial Anode", "عدد", "در صورت وجود در طراحی و مدارک خوردگی.", false, true)
                ]),
            [TemplateKey("ELECTRICAL", "POWER-TRANSFORMER")] = T("ELECTRICAL-POWER-TRANSFORMER-GEN-V1", "ترانسفورماتور قدرت",
                [
                    C("CORE-COIL", "CCL", "ELECTRICAL", "تجهیزات برق", "TRANSFORMER-CORE-COIL", "مجموعه هسته و سیم‌پیچ", "Core and Coil Assembly", "فازها، گروه برداری و آرایش سیم‌پیچ از مدارک سازنده."),
                    C("TANK-RADIATOR", "TNK", "ELECTRICAL", "تجهیزات برق", "TRANSFORMER-TANK-RADIATOR", "تانک و رادیاتورها", "Tank and Radiators", "رادیاتور، فن و پمپ روغن مطابق طراحی واقعی بررسی شود."),
                    C("BUSHINGS", "BSH", "ELECTRICAL", "تجهیزات برق", "TRANSFORMER-BUSHINGS", "بوشینگ‌ها", "Transformer Bushings", "سطح ولتاژ و نوع بوشینگ از پلاک تأیید شود."),
                    C("CONSERVATOR-BREATHER", "CNB", "ELECTRICAL", "تجهیزات برق", "TRANSFORMER-CONSERVATOR", "کنسرواتور و تنفسی", "Conservator and Breather", "وجود کنسرواتور و رله بوخهلتس بررسی شود."),
                    C("TAP-CHANGER", "TAP", "ELECTRICAL", "تجهیزات برق", "TRANSFORMER-TAP-CHANGER", "تپ‌چنجر و محرک", "Tap Changer", "تحت بار/بی‌بار بودن و محرک تأیید شود.")
                ],
                [
                    P("TRF-BUSHING-KIT", "کیت بوشینگ ترانس", "Transformer Bushing Kit", "ست", "نوع، نسبت و سطح عایقی طبق پلاک.", true),
                    P("TRF-SILICA-GEL", "سیلیکاژل تنفسی", "Silica Gel", "کیلوگرم", "رنگ/نوع و مقدار طبق محفظه تنفسی.", false, true),
                    P("TRF-GASKET-KIT", "کیت گسکت ترانس", "Transformer Gasket Kit", "ست", "فلنج‌ها و دریچه‌های قابل بازشدن.", false, true),
                    P("TRF-OIL", "روغن عایقی ترانس", "Insulating Oil", "لیتر", "نوع و حجم مطابق استاندارد/پلاک و نتایج آزمون.", false, true),
                    P("TRF-COOLING-FAN", "فن خنک‌کننده رادیاتور", "Radiator Cooling Fan", "عدد", "فقط در ترانس‌های دارای خنک‌کاری اجباری.", false)
                ]),
            [TemplateKey("ELECTRICAL", "DIESEL-GENERATOR")] = T("ELECTRICAL-DIESEL-GENERATOR-GEN-V1", "دیزل ژنراتور",
                [
                    C("DIESEL-ENGINE", "ENG", "ELECTRICAL", "تجهیزات برق", "GENSET-DIESEL-ENGINE", "موتور دیزل", "Diesel Engine", "مدل موتور، تعداد سیلندر و آرایش جانبی از پلاک تأیید شود."),
                    C("ALTERNATOR", "ALT", "ELECTRICAL", "تجهیزات برق", "GENSET-ALTERNATOR", "آلترناتور", "Alternator", "توان، ولتاژ و کلاس عایقی مطابق پلاک."),
                    C("FUEL-SYSTEM", "FUE", "ELECTRICAL", "تجهیزات برق", "GENSET-FUEL-SYSTEM", "سامانه سوخت", "Fuel System", "مخزن روزانه، پمپ و فیلترهای واقعی شناسایی شوند."),
                    C("COOLING-SYSTEM", "CLG", "ELECTRICAL", "تجهیزات برق", "GENSET-COOLING-SYSTEM", "سامانه خنک‌کاری", "Cooling System", "رادیاتور و مدار آب/هوا بررسی شود."),
                    C("CONTROL-START", "CTL", "ELECTRICAL", "تجهیزات برق", "GENSET-CONTROL-START", "کنترلر و راه‌اندازی", "Control and Starting System", "باتری، شارژر و تابلو کنترل تطبیق شوند.")
                ],
                [
                    P("GENSET-OIL-FILTER", "فیلتر روغن موتور", "Engine Oil Filter", "عدد", "شماره فنی از پلاک موتور/کاتالوگ.", true, true),
                    P("GENSET-FUEL-FILTER", "فیلتر گازوئیل", "Fuel Filter", "عدد", "فیلتر اولیه/ثانویه در صورت وجود.", true, true),
                    P("GENSET-AIR-FILTER", "فیلتر هوای موتور", "Engine Air Filter", "عدد", "نوع خشک/روغنی و ابعاد تأیید شود.", true, true),
                    P("GENSET-ENGINE-OIL", "روغن موتور دیزل", "Diesel Engine Oil", "لیتر", "گرید و حجم فقط طبق سازنده موتور.", false, true),
                    P("GENSET-COOLANT", "ضدیخ/سیال خنک‌کننده", "Engine Coolant", "لیتر", "نوع شیمیایی و نسبت اختلاط از OEM.", false, true),
                    P("GENSET-START-BATTERY", "باتری استارت", "Starting Battery", "عدد", "ولتاژ، ظرفیت و جریان استارت از مشخصات ژنراتور.", false)
                ]),
            [TemplateKey("ELECTRICAL", "MV-LV-SWITCHGEAR")] = T("ELECTRICAL-SWITCHGEAR-GEN-V1", "تابلو و سوئیچگیر",
                [
                    C("CIRCUIT-BREAKER", "CBR", "ELECTRICAL", "تجهیزات برق", "SWITCHGEAR-CIRCUIT-BREAKER", "کلید قدرت", "Circuit Breaker", "خلأ/SF6/هوایی و جریان نامی از پلاک تأیید شود."),
                    C("BUSBAR-SYSTEM", "BUS", "ELECTRICAL", "تجهیزات برق", "SWITCHGEAR-BUSBAR", "سیستم شینه", "Busbar System", "جریان نامی، سطح عایقی و آرایش شینه‌ها تأیید شود."),
                    C("PROTECTION-RELAY", "PRT", "ELECTRICAL", "تجهیزات برق", "SWITCHGEAR-PROTECTION-RELAY", "رله حفاظتی", "Protection Relay", "مدل، تنظیمات مصوب و نسخه فایل پیکربندی ثبت شود."),
                    C("CT-PT", "CTP", "ELECTRICAL", "تجهیزات برق", "SWITCHGEAR-INSTRUMENT-TRANSFORMERS", "ترانس‌های جریان و ولتاژ", "CT and VT", "نسبت، کلاس و قطبیت از مدارک تست."),
                    C("CABLE-COMPARTMENT", "CAB", "ELECTRICAL", "تجهیزات برق", "SWITCHGEAR-CABLE-COMPARTMENT", "محفظه کابل و ترمینال", "Cable Compartment", "آرایش کابل و ارت مطابق نقشه تک‌خطی.")
                ],
                [
                    P("SWGR-CONTACT-KIT", "کیت کنتاکت کلید", "Circuit Breaker Contact Kit", "ست", "مدل و سازنده کلید باید دقیقاً تطبیق شود.", true),
                    P("SWGR-TRIP-COIL", "بوبین قطع/وصل", "Trip and Close Coil", "عدد", "ولتاژ فرمان و شماره فنی از نقشه سازنده.", true),
                    P("SWGR-RELAY", "رله حفاظتی یدکی", "Protection Relay", "عدد", "مدل و فایل تنظیمات مصوب لازم است.", true),
                    P("SWGR-INSULATOR", "مقره و عایق شینه", "Busbar Insulator", "عدد", "سطح ولتاژ و فاصله خزشی تأیید شود.", false),
                    P("SWGR-AUX-CONTACT", "کنتاکت کمکی و میکروسوئیچ", "Auxiliary Contact", "ست", "سازگاری مکانیکی با مدل کلید بررسی شود.", false, true)
                ]),
            [TemplateKey("ELECTRICAL", "UPS")] = T("ELECTRICAL-UPS-GEN-V1", "دستگاه UPS",
                [
                    C("RECTIFIER-CHARGER", "REC", "ELECTRICAL", "تجهیزات برق", "UPS-RECTIFIER-CHARGER", "یکسوساز و شارژر", "Rectifier and Charger", "توپولوژی و توان شارژر از پلاک تأیید شود."),
                    C("INVERTER", "INV", "ELECTRICAL", "تجهیزات برق", "UPS-INVERTER", "اینورتر", "Inverter", "توان، فاز و فناوری اینورتر بررسی شود."),
                    C("BATTERY-BANK", "BAT", "ELECTRICAL", "تجهیزات برق", "UPS-BATTERY-BANK", "بانک باتری", "Battery Bank", "تعداد رشته، فناوری و تاریخ ساخت باتری تأیید شود."),
                    C("STATIC-BYPASS", "BYP", "ELECTRICAL", "تجهیزات برق", "UPS-STATIC-BYPASS", "بای‌پس استاتیک و تعمیراتی", "Static and Maintenance Bypass", "آرایش بای‌پس داخلی/خارجی مطابق نقشه بررسی شود."),
                    C("COOLING-CONTROL", "CLC", "ELECTRICAL", "تجهیزات برق", "UPS-COOLING-CONTROL", "خنک‌کاری و کنترل", "Cooling and Control", "فن‌ها، کنترلر و آلارم‌ها شناسایی شوند.")
                ],
                [
                    P("UPS-BATTERY-MODULE", "ماژول باتری", "UPS Battery Module", "عدد", "فناوری، ولتاژ، ظرفیت و تاریخ ساخت از پلاک.", true),
                    P("UPS-FAN", "فن خنک‌کننده UPS", "UPS Cooling Fan", "عدد", "مدل و ولتاژ فن با سازنده تأیید شود.", false),
                    P("UPS-CAPACITOR-KIT", "کیت خازن DC/AC", "DC and AC Capacitor Kit", "ست", "ولتاژ و ظرفیت طبق طراحی سازنده.", true, true),
                    P("UPS-FUSE-KIT", "کیت فیوز حفاظتی", "Protection Fuse Kit", "ست", "کلاس و ظرفیت قطع از نقشه مدار.", false, true),
                    P("UPS-AIR-FILTER", "فیلتر هوای کابین", "Cabinet Air Filter", "عدد", "در UPSهای دارای فیلتر قابل تعویض.", false, true)
                ]),
            [TemplateKey("FIRE-AND-SAFETY", "FIRE-PUMP")] = T("FIRE-FIRE-PUMP-GEN-V1", "پمپ آتش‌نشانی",
                [
                    C("PUMP-END", "PMP", "ROT", "تجهیزات دوار", "FIRE-PUMP-END", "مجموعه هیدرولیکی پمپ", "Fire Pump Hydraulic End", "پمپ افقی/عمودی و آرایش مکش/دهش تأیید شود."),
                    C("DRIVER", "DRV", "FIRE-AND-SAFETY", "آتش‌نشانی و ایمنی", "FIRE-PUMP-DRIVER", "محرک پمپ", "Pump Driver", "الکتروموتور یا موتور دیزل بودن محرک تأیید شود.", true),
                    C("JOCKEY-PUMP", "JOK", "FIRE-AND-SAFETY", "آتش‌نشانی و ایمنی", "FIRE-JOCKEY-PUMP", "پمپ جوکی", "Jockey Pump", "وجود پمپ جوکی و مستقل بودن آن بررسی شود."),
                    C("CONTROLLER", "CTL", "ELECTRICAL", "تجهیزات برق", "FIRE-PUMP-CONTROLLER", "تابلو کنترل پمپ", "Fire Pump Controller", "استاندارد، حالت راه‌اندازی و آلارم‌ها با مدارک تأیید شود."),
                    C("TEST-HEADER", "TST", "FIRE-AND-SAFETY", "آتش‌نشانی و ایمنی", "FIRE-PUMP-TEST-HEADER", "کلکتور/هدر تست", "Test Header", "وجود و آرایش خروجی‌های تست بازدید شود.")
                ],
                [
                    P("FIRE-PUMP-SEAL", "کیت آب‌بند پمپ آتش‌نشانی", "Fire Pump Seal Kit", "ست", "نوع آب‌بند از سازنده پمپ تأیید شود.", true, true),
                    P("FIRE-PUMP-BEARING", "کیت یاتاقان پمپ", "Fire Pump Bearing Kit", "ست", "شماره فنی از نقشه قطعات.", true),
                    P("FIRE-PUMP-IMPELLER", "پروانه پمپ آتش‌نشانی", "Fire Pump Impeller", "عدد", "قطر و جنس طبق منحنی و سازنده.", true),
                    P("FIRE-PUMP-COUPLING", "المان کوپلینگ", "Coupling Element", "عدد", "در صورت وجود کوپلینگ انعطاف‌پذیر.", false, true),
                    P("FIRE-PUMP-CONTROLLER-BAT", "باتری/فیوز تابلو کنترل", "Controller Battery and Fuse", "ست", "ولتاژ و نوع از نقشه تابلو.", false, true)
                ]),
            [TemplateKey("FIRE-AND-SAFETY", "FIRE-EXTINGUISHER")] = T("FIRE-EXTINGUISHER-GEN-V1", "خاموش‌کننده آتش‌نشانی",
                [
                    C("CYLINDER-BODY", "CYL", "FIRE-AND-SAFETY", "آتش‌نشانی و ایمنی", "EXTINGUISHER-CYLINDER", "سیلندر و بدنه", "Cylinder Body", "نوع ماده، ظرفیت و تاریخ آزمون هیدرواستاتیک کنترل شود."),
                    C("VALVE-HEAD", "VLV", "FIRE-AND-SAFETY", "آتش‌نشانی و ایمنی", "EXTINGUISHER-VALVE-HEAD", "شیر و سرسیلندر", "Valve and Head Assembly", "سازگاری شیر با عامل و فشار کاری تأیید شود."),
                    C("HOSE-NOZZLE", "HOS", "FIRE-AND-SAFETY", "آتش‌نشانی و ایمنی", "EXTINGUISHER-HOSE-NOZZLE", "شلنگ و نازل", "Hose and Nozzle", "وجود شلنگ و نوع نازل براساس مدل بررسی شود."),
                    C("PRESSURE-INDICATOR", "GAG", "FIRE-AND-SAFETY", "آتش‌نشانی و ایمنی", "EXTINGUISHER-PRESSURE-GAUGE", "گیج فشار و ضامن", "Pressure Gauge and Safety Pin", "فقط در خاموش‌کننده‌های دارای گیج.")
                ],
                [
                    P("EXTINGUISHER-AGENT", "ماده خاموش‌کننده شارژ", "Extinguishing Agent Refill", "کیلوگرم", "عامل و جرم شارژ دقیق از برچسب سیلندر.", true, true),
                    P("EXTINGUISHER-VALVE-SEAL", "پلمب و کیت آب‌بندی شیر", "Valve Seal Kit", "ست", "سازگاری با مدل شیر تأیید شود.", false, true),
                    P("EXTINGUISHER-HOSE", "شلنگ خاموش‌کننده", "Extinguisher Hose", "عدد", "طول، فشار و اتصال طبق مدل.", false),
                    P("EXTINGUISHER-GAUGE", "گیج فشار خاموش‌کننده", "Extinguisher Pressure Gauge", "عدد", "رنج و رزوه از سازنده.", false),
                    P("EXTINGUISHER-PIN", "ضامن و پلمب ایمنی", "Safety Pin and Seal", "ست", "پس از سرویس/شارژ تعویض شود.", false, true)
                ]),
            [TemplateKey("FIRE-AND-SAFETY", "GAS-DETECTOR")] = T("FIRE-GAS-DETECTOR-GEN-V1", "دتکتور گاز",
                [
                    C("SENSOR-HEAD", "SNS", "FIRE-AND-SAFETY", "آتش‌نشانی و ایمنی", "GAS-DETECTOR-SENSOR-HEAD", "هد حسگر", "Sensor Head", "گاز هدف، فناوری حسگر و محدوده اندازه‌گیری تأیید شود."),
                    C("TRANSMITTER", "TRN", "FIRE-AND-SAFETY", "آتش‌نشانی و ایمنی", "GAS-DETECTOR-TRANSMITTER", "ترانسمیتر", "Transmitter", "خروجی و پروتکل ارتباطی با سیستم کنترل تطبیق شود."),
                    C("JUNCTION-HOUSING", "JNC", "FIRE-AND-SAFETY", "آتش‌نشانی و ایمنی", "GAS-DETECTOR-JUNCTION-BOX", "جعبه اتصال و گلند", "Junction Housing", "درجه حفاظت و ورودی کابل بررسی شود.")
                ],
                [
                    P("GAS-SENSOR-CELL", "سلول حسگر گاز", "Gas Sensor Cell", "عدد", "گاز هدف و فناوری حسگر از سازنده.", true),
                    P("GAS-SENSOR-FILTER", "فیلتر/محافظ حسگر", "Sensor Filter", "عدد", "برای محیط و گاز هدف مناسب باشد.", false, true),
                    P("GAS-CALIBRATION-CAP", "کلاهک کالیبراسیون", "Calibration Cap", "عدد", "در صورت نیاز به کالیبراسیون میدانی.", false),
                    P("GAS-SEAL-KIT", "کیت گسکت و آب‌بندی", "Gas Detector Seal Kit", "ست", "برای بدنه و اتصالات ضدانفجار.", false, true),
                    P("GAS-CALIBRATION-GAS", "گاز مرجع کالیبراسیون", "Calibration Gas", "سیلندر", "غلظت و ترکیب فقط طبق دستورالعمل سازنده.", false, true)
                ]),
            [TemplateKey("MATERIAL-HANDLING", "OVERHEAD-CRANE")] = T("MATERIAL-OVERHEAD-CRANE-GEN-V1", "جرثقیل سقفی",
                [
                    C("BRIDGE-STRUCTURE", "BRG", "MATERIAL-HANDLING", "جابه‌جایی مواد", "CRANE-BRIDGE-STRUCTURE", "پل و سازه اصلی", "Bridge Structure", "تک‌پل/دوپل، دهانه و ظرفیت از پلاک تأیید شود."),
                    C("TROLLEY-HOIST", "TRH", "MATERIAL-HANDLING", "جابه‌جایی مواد", "CRANE-TROLLEY-HOIST", "ترولی و بالابر", "Trolley and Hoist", "نوع سیم‌بکسل/زنجیر و ظرفیت بالابر بررسی شود."),
                    C("END-CARRIAGE", "END", "MATERIAL-HANDLING", "جابه‌جایی مواد", "CRANE-END-CARRIAGE", "کالسکه‌های انتهایی و چرخ‌ها", "End Carriages and Wheels", "تعداد چرخ‌ها، قطر و آرایش محرک تأیید شود."),
                    C("HOOK-BLOCK", "HOK", "MATERIAL-HANDLING", "جابه‌جایی مواد", "CRANE-HOOK-BLOCK", "قلاب و بلوک قرقره", "Hook Block", "ظرفیت، ضامن و گواهی بازرسی قلاب بررسی شود."),
                    C("ELECTRICAL-CONTROL", "CTL", "ELECTRICAL", "تجهیزات برق", "CRANE-ELECTRICAL-CONTROL", "تابلو و کنترل حرکت", "Electrical Motion Control", "درایوها، لیمیت‌سوئیچ‌ها و کنترل آویز تأیید شود.")
                ],
                [
                    P("CRANE-WIRE-ROPE", "سیم‌بکسل بالابر", "Hoist Wire Rope", "متر", "قطر، ساختار و طول طبق نقشه سازنده.", true, true),
                    P("CRANE-HOOK", "قلاب باربرداری", "Lifting Hook", "عدد", "ظرفیت مجاز و گواهی تست معتبر.", true),
                    P("CRANE-BRAKE-KIT", "کیت لنت و ترمز", "Crane Brake Kit", "ست", "نوع ترمز هر حرکت تأیید شود.", true, true),
                    P("CRANE-WHEEL-BEARING", "کیت یاتاقان چرخ", "Wheel Bearing Kit", "ست", "شماره فنی از نقشه سازنده.", true),
                    P("CRANE-CONTACTOR", "کنتاکتور/قطعات فرمان", "Contactor and Control Parts", "ست", "ولتاژ بوبین و ریتینگ طبق نقشه برق.", false, true)
                ]),
            [TemplateKey("MATERIAL-HANDLING", "INDUSTRIAL-ELEVATOR")] = T("MATERIAL-INDUSTRIAL-ELEVATOR-GEN-V1", "آسانسور صنعتی",
                [
                    C("DRIVE-MACHINE", "DRV", "MATERIAL-HANDLING", "جابه‌جایی مواد", "ELEVATOR-DRIVE-MACHINE", "ماشین محرکه", "Drive Machine", "کششی/هیدرولیک بودن و ظرفیت از پلاک تأیید شود."),
                    C("CONTROLLER", "CTL", "ELECTRICAL", "تجهیزات برق", "ELEVATOR-CONTROLLER", "تابلو کنترل و درایو", "Elevator Controller", "نسخه نرم‌افزار، پارامترها و مدارک برق ثبت شوند."),
                    C("CAR-PLATFORM", "CAR", "MATERIAL-HANDLING", "جابه‌جایی مواد", "ELEVATOR-CAR-PLATFORM", "کابین و شاسی", "Car and Platform", "ظرفیت بار، ابعاد و اتصالات بررسی شود."),
                    C("DOOR-OPERATOR", "DOR", "MATERIAL-HANDLING", "جابه‌جایی مواد", "ELEVATOR-DOOR-OPERATOR", "مکانیزم درب", "Door Operator", "نوع درب و سنسورهای حفاظتی تأیید شود."),
                    C("ROPES-SAFETY-GEAR", "ROP", "MATERIAL-HANDLING", "جابه‌جایی مواد", "ELEVATOR-ROPES-SAFETY-GEAR", "سیم‌بکسل و تجهیزات ایمنی", "Ropes and Safety Gear", "ترمز ایمنی، گاورنر و سیم‌بکسل مطابق نقشه.")
                ],
                [
                    P("ELEVATOR-ROPE-SET", "ست سیم‌بکسل/تسمه کششی", "Elevator Rope or Belt Set", "ست", "نوع، قطر و تعداد رشته طبق سازنده.", true),
                    P("ELEVATOR-DOOR-ROLLER", "رولر و کفشک درب", "Door Roller and Shoe", "ست", "مدل درب و ابعاد از سازنده.", false, true),
                    P("ELEVATOR-GUIDE-SHOE", "کفشک راهنمای کابین", "Guide Shoe", "ست", "متناسب با ریل و ظرفیت.", false, true),
                    P("ELEVATOR-BRAKE-KIT", "کیت ترمز ماشین محرکه", "Drive Brake Kit", "ست", "نوع ترمز و تنظیمات باید OEM تأیید کند.", true),
                    P("ELEVATOR-LIMIT-SWITCH", "لیمیت‌سوئیچ و سنسور حدی", "Limit Switch and Sensor", "ست", "مدل و منطق عملکرد طبق مدار ایمنی.", false)
                ]),
            [TemplateKey("PRESSURE-EQUIPMENT", "PRESSURE-VESSEL")] = T("PRESSURE-VESSEL-GEN-V1", "مخزن تحت فشار",
                [
                    C("VESSEL-SHELL-HEAD", "SHL", "PRESSURE-EQUIPMENT", "تجهیزات تحت فشار", "VESSEL-SHELL-HEAD", "پوسته و عدسی‌های مخزن", "Shell and Heads", "کد طراحی، ضخامت‌ها و جنس از مدارک ساخت تأیید شود."),
                    C("PRESSURE-PROTECTION", "PSV", "PRESSURE-EQUIPMENT", "تجهیزات تحت فشار", "VESSEL-PRESSURE-PROTECTION", "سامانه حفاظت فشار", "Pressure Protection Assembly", "شیر اطمینان، دیسک انفجاری و تنظیمات با مدارک تأیید شود."),
                    C("INSTRUMENT-NOZZLES", "INS", "PRESSURE-EQUIPMENT", "تجهیزات تحت فشار", "VESSEL-INSTRUMENT-NOZZLES", "نازل‌ها و ابزار دقیق", "Nozzles and Instrumentation", "اتصالات، گیج‌ها و ترانسمیترها تطبیق داده شوند."),
                    C("SUPPORTS", "SUP", "PRESSURE-EQUIPMENT", "تجهیزات تحت فشار", "VESSEL-SUPPORTS", "ساپورت و پایه مخزن", "Vessel Supports", "اسکرت/زانویی/پایه‌ها با نقشه سازنده بررسی شوند.")
                ],
                [
                    P("VESSEL-PSV", "شیر اطمینان مخزن", "Pressure Safety Valve", "عدد", "ظرفیت و فشار تنظیم طبق مدارک و کد طراحی.", true),
                    P("VESSEL-MANWAY-GASKET", "گسکت منهول/هندهول", "Manway and Handhole Gasket", "ست", "جنس و ابعاد سازگار با سیال و دما.", false, true),
                    P("VESSEL-DRAIN-VALVE", "شیر تخلیه مخزن", "Vessel Drain Valve", "عدد", "کلاس فشاری و جنس طبق مشخصات فرایندی.", false),
                    P("VESSEL-PRESSURE-GAUGE", "گیج فشار مخزن", "Vessel Pressure Gauge", "عدد", "رنج و کلاس دقت مطابق فشار طراحی/کاری.", false),
                    P("VESSEL-VENT-VALVE", "شیر ونت/هواگیری", "Vent Valve", "عدد", "در صورت وجود در طراحی و سرویس تجهیز.", false)
                ]),
            [TemplateKey("WATER-TREATMENT", "WATER-TREATMENT-UNIT")] = T("WATER-TREATMENT-UNIT-GEN-V1", "واحد تصفیه آب",
                [
                    C("PRETREATMENT", "PRE", "WATER-TREATMENT", "تصفیه و انتقال آب", "WTP-PRETREATMENT", "پیش‌تصفیه و فیلترها", "Pretreatment and Filters", "فیلتر شنی/کربنی/کارتریجی مطابق فرآیند واقعی مشخص شود."),
                    C("MEMBRANE-OR-FILTER-SKID", "MEM", "WATER-TREATMENT", "تصفیه و انتقال آب", "WTP-MEMBRANE-FILTER-SKID", "اسکید ممبران/فیلتر", "Membrane or Filter Skid", "RO یا فناوری دیگر و تعداد مراحل از P&ID تأیید شود."),
                    C("CHEMICAL-DOSING", "DOS", "WATER-TREATMENT", "تصفیه و انتقال آب", "WTP-CHEMICAL-DOSING", "سامانه تزریق مواد شیمیایی", "Chemical Dosing System", "نوع مواد، دوزینگ‌پمپ و نقاط تزریق بررسی شود."),
                    C("PUMPS-TANKS", "PMP", "WATER-TREATMENT", "تصفیه و انتقال آب", "WTP-PUMPS-TANKS", "پمپ‌ها و مخازن", "Pumps and Tanks", "پمپ‌های تغذیه/فشار و مخازن واقعی شناسایی شوند."),
                    C("CONTROL-INSTRUMENTS", "CTL", "ELECTRICAL", "تجهیزات برق", "WTP-CONTROL-INSTRUMENTS", "تابلو کنترل و ابزار دقیق", "Control and Instrumentation", "هدایت‌سنج، فشار، دبی و کنترلر با نقشه تطبیق شوند.")
                ],
                [
                    P("WTP-CARTRIDGE-FILTER", "فیلتر کارتریجی", "Cartridge Filter", "عدد", "میکرون و ابعاد از مدارک فرآیند.", false, true),
                    P("WTP-RO-MEMBRANE", "ممبران RO", "RO Membrane", "عدد", "مدل و ظرفیت فقط طبق سازنده ممبران.", true),
                    P("WTP-RESIN", "رزین تبادل یونی", "Ion Exchange Resin", "لیتر", "نوع رزین و حجم بستر از طراحی.", false, true),
                    P("WTP-ANTISCALANT", "آنتی‌اسکالانت/مواد فرآیندی", "Antiscalant and Process Chemicals", "لیتر", "نوع و نرخ تزریق از آنالیز آب و دستورالعمل فرآیند.", false, true),
                    P("WTP-DOSING-KIT", "کیت دیافراگم و شیر دوزینگ‌پمپ", "Dosing Pump Service Kit", "ست", "مدل پمپ و سازگاری شیمیایی تأیید شود.", false, true),
                    P("WTP-PUMP-SEAL", "کیت آب‌بند پمپ‌های واحد", "Water Treatment Pump Seal Kit", "ست", "برای هر پمپ با شماره تجهیز مجزا تطبیق شود.", false, true)
                ])
        };

    public static IEndpointRouteBuilder MapAssetEngineeringProposalEndpoints(
        this IEndpointRouteBuilder endpoints)
    {
        var group = endpoints.MapGroup("/api/v1/assets/{assetId:guid}/engineering-proposal")
            .WithTags("AssetEngineeringProposal");
        group.MapGet("", GetProposal)
            .RequireAuthorization(AuthenticationPolicies.AssetRead);
        group.MapPost("/apply", Apply)
            .RequireAuthorization(AuthenticationPolicies.AssetWrite);
        return endpoints;
    }

    private static async Task<IResult> GetProposal(
        Guid assetId,
        FacilitiesDbContext db,
        RequestActor actor,
        CancellationToken cancellationToken)
    {
        var asset = await db.Assets.AsNoTracking()
            .SingleOrDefaultAsync(x => x.Id == assetId && x.TenantId == actor.TenantId, cancellationToken);
        if (asset is null) return Results.NotFound();

        var type = await db.AssetTypes.AsNoTracking()
            .SingleAsync(x => x.Id == asset.AssetTypeId && x.TenantId == actor.TenantId, cancellationToken);
        var family = await db.AssetFamilies.AsNoTracking()
            .SingleAsync(x => x.Id == type.AssetFamilyId && x.TenantId == actor.TenantId, cancellationToken);
        if (!Templates.TryGetValue(TemplateKey(family.Code, type.Code), out var template))
        {
            return Results.Ok(new
            {
                supported = false,
                parentAssetId = asset.Id,
                parentVersion = asset.Version,
                message = "برای این نوع تجهیز هنوز الگوی مهندسی در کاتالوگ دابریا تعریف نشده است."
            });
        }

        var existingParts = await db.AssetBillOfMaterialItems.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && x.AssetId == asset.Id)
            .Select(x => new { x.PartNumber, x.ReferenceSourceCode })
            .ToListAsync(cancellationToken);
        var existingChildCodes = await db.Assets.AsNoTracking()
            .Where(x => x.TenantId == actor.TenantId && x.ParentAssetId == asset.Id)
            .Select(x => x.Code)
            .ToListAsync(cancellationToken);

        return Results.Ok(new
        {
            supported = true,
            parentAssetId = asset.Id,
            parentCode = asset.Code,
            parentVersion = asset.Version,
            equipmentName = type.Name,
            familyCode = family.Code,
            templateCode = template.Code,
            templateRevision = 1,
            source = "DABERIA curated generic engineering template",
            manufacturer = asset.Manufacturer,
            model = asset.Model,
            oemMatched = false,
            warnings = new[]
            {
                "این الگو عمومی و نقطه شروع مهندسی است؛ با کاتالوگ OEM سازنده/مدل تطبیق نشده است.",
                "زیرتجهیزات پیشنهادی را با تجهیز نصب‌شده مقایسه کنید و موارد ناموجود را از انتخاب خارج کنید.",
                "شماره فنی OEM، مقدار نصب‌شده و دوره تعویض حدس زده نمی‌شود و تا زمان تأیید خالی می‌ماند."
            },
            subassemblies = template.Children.Select(x => new
            {
                key = x.Key,
                codeSuffix = x.CodeSuffix,
                familyCode = x.FamilyCode,
                familyName = x.FamilyName,
                assetTypeCode = x.AssetTypeCode,
                name = x.Name,
                englishName = x.EnglishName,
                reviewNote = x.ReviewNote,
                requiresInstalledConfirmation = true,
                maintenancePackageAvailable = x.MaintenancePackageAvailable,
                alreadyRegistered = existingChildCodes.Contains(GenerateChildCode(asset.Code, x.CodeSuffix))
            }),
            bomItems = template.Parts.Select(x => new
            {
                key = x.Key,
                itemCode = "DAB-" + x.Key,
                name = x.Name,
                englishName = x.EnglishName,
                unit = x.Unit,
                usageLocation = x.UsageLocation,
                installedQuantity = (decimal?)null,
                manufacturer = (string?)null,
                manufacturerPartNumber = (string?)null,
                importance = "ReviewRequired",
                isCritical = x.IsCritical,
                replacementIntervalValue = (int?)null,
                replacementIntervalUnit = (string?)null,
                replacementCondition = "طبق دستورالعمل OEM همین سازنده/مدل یا وضعیت واقعی قطعه؛ پیش از تعیین دوره PM تأیید شود.",
                inventoryItemCode = (string?)null,
                alreadyRegistered = existingParts.Any(y =>
                    string.Equals(y.PartNumber, "DAB-" + x.Key, StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(y.ReferenceSourceCode, ReferenceSourceCode(template.Code, x.Key), StringComparison.OrdinalIgnoreCase)),
                verificationStatus = "NeedsReview"
            })
        });
    }

    private static async Task<IResult> Apply(
        Guid assetId,
        ApplyAssetEngineeringProposalRequest request,
        FacilitiesDbContext db,
        RequestActor actor,
        HttpContext httpContext,
        CancellationToken cancellationToken)
    {
        if (request.ExpectedParentVersion < 1)
            return Results.BadRequest(new { error = "نسخه تجهیز اصلی معتبر نیست." });

        var parent = await db.Assets.SingleOrDefaultAsync(
            x => x.Id == assetId && x.TenantId == actor.TenantId, cancellationToken);
        if (parent is null) return Results.NotFound();
        if (parent.Version != request.ExpectedParentVersion)
            return Results.Conflict(new { error = "شناسنامه تجهیز تغییر کرده است؛ پیشنهاد را تازه کنید." });
        if (parent.Status == AssetStatus.Retired)
            return Results.Conflict(new { error = "برای تجهیز اسقاط‌شده ساختار ایجاد نمی‌شود." });

        var parentType = await db.AssetTypes.SingleAsync(
            x => x.Id == parent.AssetTypeId && x.TenantId == actor.TenantId, cancellationToken);
        var parentFamily = await db.AssetFamilies.SingleAsync(
            x => x.Id == parentType.AssetFamilyId && x.TenantId == actor.TenantId, cancellationToken);
        if (!Templates.TryGetValue(TemplateKey(parentFamily.Code, parentType.Code), out var template))
            return Results.BadRequest(new { error = "برای نوع تجهیز اصلی الگوی مهندسی تعریف نشده است." });

        var childKeys = (request.ConfirmedSubassemblyKeys ?? [])
            .Where(x => !string.IsNullOrWhiteSpace(x))
            .Select(x => x.Trim().ToUpperInvariant())
            .Distinct(StringComparer.Ordinal)
            .ToArray();
        var bomKeys = (request.BomItemCodes ?? [])
            .Where(x => !string.IsNullOrWhiteSpace(x))
            .Select(x => x.Trim().ToUpperInvariant())
            .Distinct(StringComparer.Ordinal)
            .ToArray();

        if (childKeys.Length == 0 && bomKeys.Length == 0)
            return Results.BadRequest(new { error = "حداقل یک زیرتجهیز یا قلم BOM انتخاب شود." });
        if (childKeys.Any(key => template.Children.All(x => x.Key != key)) ||
            bomKeys.Any(key => template.Parts.All(x => x.Key != key)))
            return Results.BadRequest(new { error = "کلید انتخاب‌شده در الگوی معتبر دابریا وجود ندارد." });

        await using var transaction = await db.Database.BeginTransactionAsync(cancellationToken);
        try
        {
            var now = DateTimeOffset.UtcNow;
            var createdChildren = new List<Asset>();
            var selectedChildren = new List<(Asset Asset, string TypeCode)>();
            var createdBomItems = new List<AssetBillOfMaterialItem>();
            var skippedExisting = 0;

            foreach (var key in childKeys)
            {
                var definition = template.Children.Single(x => x.Key == key);
                var childType = await EnsureTypeAsync(db, actor, definition, now, cancellationToken);
                var code = GenerateChildCode(parent.Code, definition.CodeSuffix);
                var existing = await db.Assets.SingleOrDefaultAsync(
                    x => x.TenantId == actor.TenantId && x.Code == code, cancellationToken);
                if (existing is not null)
                {
                    if (existing.ParentAssetId == parent.Id && existing.AssetTypeId == childType.Id)
                    {
                        skippedExisting++;
                        selectedChildren.Add((existing, definition.AssetTypeCode));
                        continue;
                    }

                    return Results.Conflict(new
                    {
                        error = "کد خودکار زیرتجهیز برای دارایی دیگری استفاده شده است.",
                        conflictingCode = code
                    });
                }

                var child = new Asset
                {
                    Id = Guid.NewGuid(),
                    TenantId = actor.TenantId,
                    SiteId = parent.SiteId,
                    AssetTypeId = childType.Id,
                    FunctionalLocationId = parent.FunctionalLocationId,
                    ParentAssetId = parent.Id,
                    Code = code,
                    Name = definition.Name,
                    Description = "زیرتجهیز پیشنهادی عمومی دابریا؛ وجود، مرز و مشخصات واقعی پیش از بهره‌برداری تأیید شود.",
                    Manufacturer = null,
                    Model = null,
                    SerialNumber = null,
                    TagNumber = null,
                    Status = AssetStatus.InService,
                    Criticality = AssetCriticality.Medium,
                    SpecificationsJson = "{}",
                    CreatedAtUtc = now,
                    UpdatedAtUtc = now,
                    CreatedByUserId = actor.UserId,
                    UpdatedByUserId = actor.UserId,
                    Version = 1
                };
                db.Assets.Add(child);
                createdChildren.Add(child);
                selectedChildren.Add((child, definition.AssetTypeCode));
            }

            var nextSortOrder = await db.AssetBillOfMaterialItems
                .Where(x => x.TenantId == actor.TenantId && x.AssetId == parent.Id)
                .Select(x => (int?)x.SortOrder)
                .MaxAsync(cancellationToken) ?? -1;
            foreach (var key in bomKeys)
            {
                var definition = template.Parts.Single(x => x.Key == key);
                var itemCode = "DAB-" + definition.Key;
                var sourceCode = ReferenceSourceCode(template.Code, definition.Key);
                var exists = await db.AssetBillOfMaterialItems.AnyAsync(
                    x => x.TenantId == actor.TenantId &&
                         x.AssetId == parent.Id &&
                         (x.PartNumber == itemCode || x.ReferenceSourceCode == sourceCode),
                    cancellationToken);
                if (exists)
                {
                    skippedExisting++;
                    continue;
                }

                nextSortOrder++;
                var item = new AssetBillOfMaterialItem
                {
                    Id = Guid.NewGuid(),
                    TenantId = actor.TenantId,
                    SiteId = parent.SiteId,
                    AssetId = parent.Id,
                    ParentItemId = null,
                    LinkedAssetId = null,
                    ReferenceSourceCode = sourceCode,
                    PartNumber = itemCode,
                    Name = definition.Name,
                    Description = definition.UsageLocation + "؛ مقدار نصب‌شده و شماره OEM باید با نقشه و پلاک تجهیز تأیید شوند.",
                    Quantity = null,
                    Unit = definition.Unit,
                    Manufacturer = null,
                    ManufacturerPartNumber = null,
                    Model = null,
                    Revision = null,
                    ReferenceDocument = null,
                    UsageLocation = definition.UsageLocation,
                    Importance = "ReviewRequired",
                    ReplacementIntervalValue = null,
                    ReplacementIntervalUnit = null,
                    ReplacementCondition = "بر اساس دستورالعمل OEM همین سازنده/مدل؛ دوره تعویض پیش از برنامه‌ریزی تأیید شود.",
                    InventoryItemCode = null,
                    VerificationStatus = "NeedsReview",
                    EvidenceSource = "DABERIA:generic-engineering-template:" + template.Code,
                    IsCritical = definition.IsCritical,
                    IsConsumable = definition.IsConsumable,
                    SortOrder = nextSortOrder,
                    CreatedAtUtc = now,
                    CreatedByUserId = actor.UserId,
                    UpdatedAtUtc = now,
                    UpdatedByUserId = actor.UserId,
                    Version = 1
                };
                db.AssetBillOfMaterialItems.Add(item);
                createdBomItems.Add(item);
            }

            db.AuditEvents.Add(new AuditEvent
            {
                Id = Guid.NewGuid(),
                TenantId = actor.TenantId,
                ActorUserId = actor.UserId,
                EntityType = "AssetEngineeringProposal",
                EntityId = parent.Id,
                Action = "Applied",
                OccurredAtUtc = now,
                CorrelationId = httpContext.TraceIdentifier,
                DetailsJson = JsonSerializer.Serialize(new
                {
                    templateCode = template.Code,
                    createdChildIds = createdChildren.Select(x => x.Id).ToArray(),
                    childKeys,
                    bomKeys,
                    verificationStatus = "NeedsReview"
                }, AuditOptions)
            });

            await db.SaveChangesAsync(cancellationToken);
            await transaction.CommitAsync(cancellationToken);

            return Results.Ok(new
            {
                parentAssetId = parent.Id,
                templateCode = template.Code,
                createdSubassemblies = createdChildren.Select(x => new
                {
                    id = x.Id,
                    code = x.Code,
                    name = x.Name,
                    parentAssetId = x.ParentAssetId,
                    assetTypeId = x.AssetTypeId
                }).ToArray(),
                selectedSubassemblies = selectedChildren.Select(x => new
                {
                    id = x.Asset.Id,
                    code = x.Asset.Code,
                    name = x.Asset.Name,
                    assetTypeCode = x.TypeCode,
                    parentAssetId = x.Asset.ParentAssetId
                }).ToArray(),
                createdBomItems = createdBomItems.Select(x => new
                {
                    id = x.Id,
                    itemCode = x.PartNumber,
                    name = x.Name,
                    quantity = x.Quantity,
                    unit = x.Unit,
                    verificationStatus = x.VerificationStatus
                }).ToArray(),
                skippedExisting
            });
        }
        catch (DbUpdateException)
        {
            await transaction.RollbackAsync(cancellationToken);
            return Results.Conflict(new
            {
                error = "ثبت گروهی با تعارض داده روبه‌رو شد؛ هیچ بخشی ذخیره نشد. پیشنهاد را تازه کنید."
            });
        }
    }

    private static async Task<AssetType> EnsureTypeAsync(
        FacilitiesDbContext db,
        RequestActor actor,
        Subassembly definition,
        DateTimeOffset now,
        CancellationToken cancellationToken)
    {
        var family = await db.AssetFamilies.SingleOrDefaultAsync(
            x => x.TenantId == actor.TenantId && x.Code == definition.FamilyCode,
            cancellationToken);
        if (family is null)
        {
            family = new AssetFamily
            {
                Id = Guid.NewGuid(),
                TenantId = actor.TenantId,
                Code = definition.FamilyCode,
                Name = definition.FamilyName,
                Description = "خانواده مرجع زیرتجهیزات پیشنهاد مهندسی دابریا.",
                IsActive = true,
                CreatedAtUtc = now,
                UpdatedAtUtc = now,
                CreatedByUserId = actor.UserId,
                UpdatedByUserId = actor.UserId,
                Version = 1
            };
            db.AssetFamilies.Add(family);
            await db.SaveChangesAsync(cancellationToken);
        }

        var assetType = await db.AssetTypes.SingleOrDefaultAsync(
            x => x.TenantId == actor.TenantId &&
                 x.AssetFamilyId == family.Id &&
                 x.Code == definition.AssetTypeCode,
            cancellationToken);
        if (assetType is null)
        {
            assetType = new AssetType
            {
                Id = Guid.NewGuid(),
                TenantId = actor.TenantId,
                AssetFamilyId = family.Id,
                Code = definition.AssetTypeCode,
                Name = definition.Name,
                Description = "نوع دارایی مستقل برای ساختار پیشنهادی دابریا؛ مشخصات پلاک پس از بازدید تکمیل شود.",
                SpecificationSchemaJson = """{"fields":[]}""",
                IsActive = true,
                CreatedAtUtc = now,
                CreatedByUserId = actor.UserId,
                Version = 1
            };
            db.AssetTypes.Add(assetType);
            await db.SaveChangesAsync(cancellationToken);
        }

        return assetType;
    }

    private static EquipmentTemplate T(
        string code,
        string name,
        Subassembly[] children,
        BomPart[] parts) => new(code, name, children, parts);

    private static Subassembly C(
        string key,
        string codeSuffix,
        string familyCode,
        string familyName,
        string assetTypeCode,
        string name,
        string englishName,
        string reviewNote,
        bool maintenancePackageAvailable = false) =>
        new(key, codeSuffix, familyCode, familyName, assetTypeCode, name, englishName, reviewNote, maintenancePackageAvailable);

    private static BomPart P(
        string key,
        string name,
        string englishName,
        string unit,
        string usageLocation,
        bool isCritical = false,
        bool isConsumable = false) =>
        new(key, name, englishName, unit, usageLocation, isCritical, isConsumable);

    private static string TemplateKey(string familyCode, string typeCode) =>
        familyCode.Trim().ToUpperInvariant() + ":" + typeCode.Trim().ToUpperInvariant();

    private static string ReferenceSourceCode(string templateCode, string partKey) =>
        "DABERIA:GENERIC:" + templateCode + ":" + partKey;

    private static string GenerateChildCode(string parentCode, string suffix)
    {
        var safeParent = string.Concat(parentCode.ToUpperInvariant()
            .Where(character => char.IsAsciiLetterOrDigit(character) || character is '-' or '_'))
            .Trim('-', '_');
        var maximumParentLength = Math.Max(1, 40 - suffix.Length - 1);
        if (safeParent.Length > maximumParentLength)
            safeParent = safeParent[..maximumParentLength];
        return safeParent + "-" + suffix;
    }

    private sealed record EquipmentTemplate(
        string Code,
        string Name,
        Subassembly[] Children,
        BomPart[] Parts);

    private sealed record Subassembly(
        string Key,
        string CodeSuffix,
        string FamilyCode,
        string FamilyName,
        string AssetTypeCode,
        string Name,
        string EnglishName,
        string ReviewNote,
        bool MaintenancePackageAvailable = false);

    private sealed record BomPart(
        string Key,
        string Name,
        string EnglishName,
        string Unit,
        string UsageLocation,
        bool IsCritical,
        bool IsConsumable);
}

public sealed record ApplyAssetEngineeringProposalRequest(
    int ExpectedParentVersion,
    string[]? ConfirmedSubassemblyKeys,
    string[]? BomItemCodes);
