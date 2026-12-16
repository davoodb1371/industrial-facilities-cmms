final industrialEquipmentStarterCatalog = <Map<String, dynamic>>[
  {
    'code': 'ROT',
    'name': 'تجهیزات دوار',
    'description': 'پمپ‌ها، کمپرسورها، موتورها، گیربکس‌ها و فن‌ها',
    'types': [
      {
        'code': 'CENTRIFUGAL-PUMP',
        'name': 'پمپ سانتریفیوژ',
        'description': 'پمپ‌های سانتریفیوژ افقی و عمودی',
        'fields': [
          _f('ratedFlowM3H', 'دبی نامی (مترمکعب بر ساعت)', 'decimal'),
          _f('ratedHeadM', 'هد نامی (متر)', 'decimal'),
          _f('motorPowerKw', 'توان موتور (کیلووات)', 'decimal'),
          _f('ratedSpeedRpm', 'سرعت نامی (دور بر دقیقه)', 'integer'),
          _f('sealType', 'نوع آب‌بند', 'enum', options: ['مکانیکی', 'نخ گرافیتی', 'مغناطیسی', 'سایر'], required: false),
        ],
      },
      {
        'code': 'ELECTRIC-MOTOR',
        'name': 'الکتروموتور',
        'description': 'موتورهای القایی و سنکرون',
        'fields': [
          _f('ratedPowerKw', 'توان نامی (کیلووات)', 'decimal'),
          _f('ratedVoltageV', 'ولتاژ نامی (ولت)', 'integer'),
          _f('ratedCurrentA', 'جریان نامی (آمپر)', 'decimal'),
          _f('ratedSpeedRpm', 'سرعت نامی (دور بر دقیقه)', 'integer'),
          _f('insulationClass', 'کلاس عایقی', 'enum', options: ['B', 'F', 'H', 'سایر'], required: false),
        ],
      },
      {
        'code': 'GEARBOX',
        'name': 'گیربکس صنعتی',
        'description': 'گیربکس‌های صنعتی و کاهنده دور',
        'fields': [
          _f('transmissionRatio', 'نسبت تبدیل', 'decimal'),
          _f('ratedPowerKw', 'توان نامی (کیلووات)', 'decimal'),
          _f('inputSpeedRpm', 'سرعت ورودی (دور بر دقیقه)', 'integer'),
          _f('oilGrade', 'گرید روغن', 'text', required: false),
        ],
      },
      {
        'code': 'INDUSTRIAL-FAN',
        'name': 'فن صنعتی',
        'description': 'فن‌های سانتریفیوژ و محوری',
        'fields': [
          _f('airFlowM3H', 'دبی هوا (مترمکعب بر ساعت)', 'decimal'),
          _f('staticPressurePa', 'فشار استاتیک (پاسکال)', 'decimal'),
          _f('motorPowerKw', 'توان موتور (کیلووات)', 'decimal'),
          _f('fanTechnology', 'نوع فن', 'enum', options: ['سانتریفیوژ', 'محوری', 'جریان مختلط']),
        ],
      },
    ],
  },
  {
    'code': 'AIR',
    'name': 'هوای فشرده',
    'description': 'کمپرسور اسکرو، درایر، مخزن هوای فشرده و فیلترهای خط',
    'types': [
      {
        'code': 'SCREW-COMPRESSOR',
        'name': 'کمپرسور اسکرو',
        'description': 'کمپرسور اسکرو روغنی یا بدون روغن؛ بسته نگهداری مرجع برای این نوع موجود است',
        'keywords': ['کمپرسور هوا', 'کمپرسور باد', 'کمپرسور اسکرو', 'کمپرسور هوای فشرده', 'air compressor'],
        'referenceMaintenancePackage': true,
        'fields': [
          _f('capacityM3Min', 'ظرفیت نامی (m³/min)', 'decimal'),
          _f('workingPressureBar', 'فشار کاری (bar)', 'decimal'),
          _f('motorPowerKw', 'توان موتور (kW)', 'decimal'),
          _f('oilType', 'نوع روغن/سیال روانکار', 'text', required: false),
        ],
      },
      {
        'code': 'RECIPROCATING-COMPRESSOR',
        'name': 'کمپرسور پیستونی / رفت‌وبرگشتی',
        'description': 'کمپرسور جابه‌جایی مثبت پیستونی؛ برنامه سازنده باید بر اساس مدل و سیکل بار دریافت شود',
        'fields': [
          _f('capacityM3Min', 'ظرفیت نامی (m³/min)', 'decimal'),
          _f('workingPressureBar', 'فشار کاری (bar)', 'decimal'),
          _f('motorPowerKw', 'توان موتور (kW)', 'decimal'),
          _f('numberOfStages', 'تعداد مراحل تراکم', 'integer', required: false),
          _f('lubricationType', 'نوع روانکاری', 'text', required: false),
        ],
      },
      {
        'code': 'CENTRIFUGAL-COMPRESSOR',
        'name': 'کمپرسور سانتریفیوژ',
        'description': 'کمپرسور دینامیکی گریز از مرکز؛ برنامه سازنده باید با منحنی عملکرد و شرایط فرایندی تطبیق شود',
        'fields': [
          _f('capacityM3Min', 'ظرفیت نامی (m³/min)', 'decimal'),
          _f('workingPressureBar', 'فشار خروجی/کاری (bar)', 'decimal'),
          _f('motorPowerKw', 'توان موتور (kW)', 'decimal'),
          _f('ratedSpeedRpm', 'سرعت نامی (rpm)', 'integer', required: false),
          _f('numberOfStages', 'تعداد مراحل تراکم', 'integer', required: false),
        ],
      },
      {
        'code': 'AIR-DRYER',
        'name': 'درایر هوای فشرده',
        'description': 'درایر تبریدی یا جذبی',
        'keywords': ['خشک کن هوا', 'درایر هوا', 'air dryer'],
        'referenceMaintenancePackage': true,
        'fields': [
          _f('dryerTechnology', 'فناوری درایر', 'enum', options: ['تبریدی', 'جذبی', 'سایر']),
          _f('ratedFlowM3Min', 'دبی نامی (m³/min)', 'decimal'),
          _f('pressureDewPointC', 'نقطه شبنم فشاری (°C)', 'decimal'),
        ],
      },
      {
        'code': 'AIR-RECEIVER',
        'name': 'مخزن هوای فشرده',
        'description': 'مخزن ذخیره و بالانس هوای فشرده',
        'keywords': ['مخزن باد', 'مخزن هوای فشرده', 'رسیور', 'air receiver'],
        'referenceMaintenancePackage': true,
        'fields': [
          _f('volumeM3', 'حجم (m³)', 'decimal'),
          _f('designPressureBar', 'فشار طراحی (bar)', 'decimal'),
          _f('designTemperatureC', 'دمای طراحی (°C)', 'decimal'),
        ],
      },
      {
        'code': 'LINE-FILTER',
        'name': 'فیلتر خط هوای فشرده',
        'description': 'فیلتر ذرات، روغن یا رطوبت در شبکه هوای فشرده',
        'keywords': ['فیلتر کمپرسور', 'فیلتر خط هوا', 'فیلتر هوای فشرده', 'line filter'],
        'referenceMaintenancePackage': true,
        'fields': [
          _f('filterGrade', 'کلاس فیلتراسیون', 'text'),
          _f('ratedFlowM3Min', 'دبی نامی (m³/min)', 'decimal'),
          _f('maxDifferentialPressureBar', 'حد اختلاف فشار (bar)', 'decimal'),
        ],
      },
    ],
  },
  {
    'code': 'THERMAL-UTILITIES',
    'name': 'تجهیزات حرارتی و برودتی',
    'description': 'دیگ بخار، چیلر، برج خنک‌کن و مبدل‌های حرارتی',
    'types': [
      {
        'code': 'STEAM-BOILER',
        'name': 'دیگ بخار',
        'description': 'دیگ بخار فایرتیوب یا واترتیوب',
        'fields': [
          _f('boilerTechnology', 'نوع دیگ', 'enum', options: ['فایرتیوب', 'واترتیوب', 'برقی', 'سایر']),
          _f('steamCapacityKgH', 'ظرفیت بخار (کیلوگرم بر ساعت)', 'decimal'),
          _f('designPressureBar', 'فشار طراحی (bar)', 'decimal'),
          _f('normalPressureBar', 'فشار کاری معمول (bar)', 'decimal'),
          _f('fuelType', 'نوع سوخت', 'enum', options: ['گاز طبیعی', 'گازوئیل', 'دوگانه‌سوز', 'برق', 'سایر'], required: false),
        ],
      },
      {
        'code': 'CHILLER',
        'name': 'چیلر',
        'description': 'چیلر تراکمی یا جذبی',
        'fields': [
          _f('chillerTechnology', 'نوع چیلر', 'enum', options: ['تراکمی هواخنک', 'تراکمی آب‌خنک', 'جذبی']),
          _f('coolingCapacityKw', 'ظرفیت سرمایش (کیلووات)', 'decimal'),
          _f('refrigerant', 'مبرد', 'text'),
          _f('compressorCount', 'تعداد کمپرسور', 'integer', required: false),
        ],
      },
      {
        'code': 'COOLING-TOWER',
        'name': 'برج خنک‌کننده',
        'description': 'برج خنک‌کننده مدار باز یا بسته',
        'fields': [
          _f('waterFlowM3H', 'دبی آب (مترمکعب بر ساعت)', 'decimal'),
          _f('fanMotorPowerKw', 'توان موتور فن (کیلووات)', 'decimal'),
          _f('towerTechnology', 'نوع برج', 'enum', options: ['مدار باز', 'مدار بسته', 'جریان مخالف', 'جریان متقاطع']),
        ],
      },
      {
        'code': 'HEAT-EXCHANGER',
        'name': 'مبدل حرارتی',
        'description': 'مبدل پوسته و لوله، صفحه‌ای یا هواخنک',
        'fields': [
          _f('exchangerTechnology', 'نوع مبدل', 'enum', options: ['پوسته و لوله', 'صفحه‌ای', 'هواخنک', 'سایر']),
          _f('heatTransferAreaM2', 'سطح انتقال حرارت (مترمربع)', 'decimal'),
          _f('designPressureBar', 'فشار طراحی (bar)', 'decimal'),
          _f('designTemperatureC', 'دمای طراحی (درجه سانتی‌گراد)', 'decimal'),
        ],
      },
    ],
  },
  {
    'code': 'ELECTRICAL',
    'name': 'تجهیزات برق و برق اضطراری',
    'description': 'ترانسفورماتورها، ژنراتورها، تابلوها و UPS',
    'types': [
      {
        'code': 'POWER-TRANSFORMER',
        'name': 'ترانسفورماتور قدرت',
        'description': 'ترانسفورماتور توزیع یا قدرت',
        'fields': [
          _f('ratedPowerKva', 'توان نامی (kVA)', 'decimal'),
          _f('primaryVoltageKv', 'ولتاژ اولیه (kV)', 'decimal'),
          _f('secondaryVoltageKv', 'ولتاژ ثانویه (kV)', 'decimal'),
          _f('coolingClass', 'کلاس خنک‌کاری', 'enum', options: ['ONAN', 'ONAF', 'خشک', 'سایر']),
        ],
      },
      {
        'code': 'DIESEL-GENERATOR',
        'name': 'دیزل ژنراتور',
        'description': 'مولد برق اضطراری یا دائم‌کار',
        'fields': [
          _f('ratedPowerKva', 'توان ظاهری نامی (kVA)', 'decimal'),
          _f('ratedVoltageV', 'ولتاژ نامی (ولت)', 'integer'),
          _f('frequencyHz', 'فرکانس (Hz)', 'integer'),
          _f('engineHours', 'کارکرد موتور (ساعت)', 'decimal', required: false),
        ],
      },
      {
        'code': 'MV-LV-SWITCHGEAR',
        'name': 'تابلو و سوئیچگیر',
        'description': 'تابلوهای فشار متوسط و ضعیف',
        'fields': [
          _f('ratedVoltageKv', 'ولتاژ نامی (kV)', 'decimal'),
          _f('ratedCurrentA', 'جریان نامی (آمپر)', 'integer'),
          _f('shortCircuitKa', 'جریان اتصال کوتاه (kA)', 'decimal'),
          _f('breakerTechnology', 'نوع کلید', 'enum', options: ['خلأ', 'SF6', 'هوایی', 'MCCB', 'MCB', 'سایر']),
        ],
      },
      {
        'code': 'UPS',
        'name': 'دستگاه UPS',
        'description': 'منبع تغذیه بدون وقفه',
        'fields': [
          _f('ratedPowerKva', 'توان نامی (kVA)', 'decimal'),
          _f('backupMinutes', 'زمان پشتیبانی (دقیقه)', 'integer'),
          _f('batteryCount', 'تعداد باتری', 'integer'),
          _f('batteryTechnology', 'فناوری باتری', 'enum', options: ['VRLA', 'لیتیوم', 'نیکل‌کادمیم', 'سایر']),
        ],
      },
    ],
  },
  {
    'code': 'FIRE-AND-SAFETY',
    'name': 'تجهیزات آتش‌نشانی و ایمنی',
    'description': 'پمپ آتش‌نشانی، خاموش‌کننده‌ها و آشکارسازهای گاز',
    'types': [
      {
        'code': 'FIRE-PUMP',
        'name': 'پمپ آتش‌نشانی',
        'description': 'پمپ اصلی، جوکی یا رزرو شبکه آتش‌نشانی',
        'fields': [
          _f('pumpRole', 'نقش پمپ', 'enum', options: ['اصلی', 'جوکی', 'رزرو']),
          _f('ratedFlowM3H', 'دبی نامی (مترمکعب بر ساعت)', 'decimal'),
          _f('ratedHeadM', 'هد نامی (متر)', 'decimal'),
          _f('driverType', 'نوع محرک', 'enum', options: ['الکتروموتور', 'دیزل', 'سایر']),
        ],
      },
      {
        'code': 'FIRE-EXTINGUISHER',
        'name': 'خاموش‌کننده آتش‌نشانی',
        'description': 'خاموش‌کننده دستی یا چرخ‌دار',
        'fields': [
          _f('extinguisherAgent', 'عامل خاموش‌کننده', 'enum', options: ['پودر و گاز', 'CO2', 'آب و فوم', 'گاز پاک', 'سایر']),
          _f('agentCapacityKg', 'ظرفیت ماده (کیلوگرم)', 'decimal'),
          _f('lastHydrostaticTest', 'تاریخ آخرین آزمون هیدرواستاتیک', 'date', required: false),
        ],
      },
      {
        'code': 'GAS-DETECTOR',
        'name': 'دتکتور گاز',
        'description': 'آشکارساز گاز ثابت',
        'fields': [
          _f('detectedGas', 'گاز هدف', 'enum', options: ['گاز طبیعی', 'H2S', 'CO', 'O2', 'LPG', 'سایر']),
          _f('measurementRange', 'محدوده اندازه‌گیری', 'text'),
          _f('lastCalibrationDate', 'تاریخ آخرین کالیبراسیون', 'date', required: false),
        ],
      },
    ],
  },
  {
    'code': 'MATERIAL-HANDLING',
    'name': 'تجهیزات جابه‌جایی مواد',
    'description': 'جرثقیل سقفی و آسانسورهای صنعتی',
    'types': [
      {
        'code': 'OVERHEAD-CRANE',
        'name': 'جرثقیل سقفی',
        'description': 'جرثقیل تک‌پل یا دوپل',
        'fields': [
          _f('ratedCapacityTon', 'ظرفیت مجاز (تن)', 'decimal'),
          _f('spanM', 'دهانه (متر)', 'decimal'),
          _f('liftingHeightM', 'ارتفاع بالابری (متر)', 'decimal'),
          _f('craneClass', 'کلاس کاری', 'text', required: false),
        ],
      },
      {
        'code': 'INDUSTRIAL-ELEVATOR',
        'name': 'آسانسور صنعتی',
        'description': 'آسانسور نفر/بار و بالابر صنعتی',
        'fields': [
          _f('ratedLoadKg', 'ظرفیت بار (کیلوگرم)', 'integer'),
          _f('ratedSpeedMs', 'سرعت نامی (متر بر ثانیه)', 'decimal'),
          _f('servedFloors', 'تعداد توقف', 'integer'),
          _f('elevatorTechnology', 'نوع محرکه', 'enum', options: ['کششی', 'هیدرولیک', 'سایر']),
        ],
      },
    ],
  },
  {
    'code': 'PRESSURE-EQUIPMENT',
    'name': 'تجهیزات تحت فشار',
    'description': 'مخازن تحت فشار و تجهیزات ذخیره‌سازی',
    'types': [
      {
        'code': 'PRESSURE-VESSEL',
        'name': 'مخزن تحت فشار',
        'description': 'مخزن فرایندی، هوای فشرده یا ذخیره‌سازی',
        'fields': [
          _f('volumeM3', 'حجم (مترمکعب)', 'decimal'),
          _f('designPressureBar', 'فشار طراحی (bar)', 'decimal'),
          _f('designTemperatureC', 'دمای طراحی (درجه سانتی‌گراد)', 'decimal'),
          _f('designCode', 'کد طراحی', 'text', required: false),
          _f('lastInspectionDate', 'تاریخ آخرین بازرسی', 'date', required: false),
        ],
      },
    ],
  },
  {
    'code': 'WATER-TREATMENT',
    'name': 'تصفیه و انتقال آب',
    'description': 'تجهیزات تصفیه، فیلتراسیون و تزریق مواد شیمیایی',
    'types': [
      {
        'code': 'WATER-TREATMENT-UNIT',
        'name': 'واحد تصفیه آب',
        'description': 'واحد فیلتر، RO، سختی‌گیر یا تصفیه شیمیایی',
        'fields': [
          _f('treatmentTechnology', 'فناوری تصفیه', 'enum', options: ['RO', 'سختی‌گیر', 'فیلتر شنی', 'فیلتر کربنی', 'تزریق مواد', 'سایر']),
          _f('capacityM3H', 'ظرفیت (مترمکعب بر ساعت)', 'decimal'),
          _f('normalConductivityUsCm', 'هدایت الکتریکی معمول (µS/cm)', 'decimal', required: false),
        ],
      },
    ],
  },
];

Map<String, dynamic> _f(
  String code,
  String label,
  String dataType, {
  List<String>? options,
  bool required = true,
}) =>
    {
      'code': code,
      'label': label,
      'dataType': dataType,
      'required': required,
      if (options != null) 'options': options,
    };
