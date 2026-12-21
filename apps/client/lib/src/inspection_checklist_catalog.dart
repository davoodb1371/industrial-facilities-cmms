class InspectionChecklistPreset {
  const InspectionChecklistPreset({
    required this.id,
    required this.code,
    required this.title,
    required this.description,
    required this.applicableAssetTypeCodes,
    required this.groups,
    required this.fields,
  });

  final String id;
  final String code;
  final String title;
  final String description;
  final List<String> applicableAssetTypeCodes;
  final List<Map<String, dynamic>> groups;
  final List<Map<String, dynamic>> fields;

  Map<String, dynamic> get schema => {
        'kind': 'inspection-checklist',
        'applicableAssetTypeCodes': applicableAssetTypeCodes,
        'groups': groups,
        'fields': fields,
      };
}

/// Equipment-aware starting points for controlled inspection forms.
/// Acceptance limits are deliberately not invented: users must align them
/// with the equipment OEM documentation and the site's approved procedures.
class InspectionChecklistCatalog {
  static const inspectionStates = ['مطلوب', 'نامطلوب', 'قابل اعمال نیست'];

  static final List<InspectionChecklistPreset> presets = [
    InspectionChecklistPreset(
      id: 'general',
      code: 'INS-GEN-001',
      title: 'چک‌لیست پایش وضعیت عمومی تجهیز',
      description:
          'الگوی پایه برای بازدید وضعیت ظاهری، نشتی، صدا، ارتعاش، اتصالات و ایمنی پیرامونی. موارد نامرتبط باید «قابل اعمال نیست» ثبت شوند.',
      applicableAssetTypeCodes: const [],
      groups: const [
        {'code': 'external', 'title': 'وضعیت ظاهری و محیطی'},
        {'code': 'operation', 'title': 'وضعیت عملکرد'},
        {'code': 'safety', 'title': 'ایمنی و قابلیت اطمینان'},
      ],
      fields: [
        ..._point('bodyCondition', 'بدنه، پوشش و خوردگی', 'وضعیت ظاهری و محیطی', 'major'),
        ..._point('externalLeakage', 'نشتی سیال، روغن یا هوا', 'وضعیت ظاهری و محیطی', 'critical'),
        ..._point('abnormalNoise', 'صدای غیرعادی', 'وضعیت عملکرد', 'major'),
        ..._point('abnormalVibration', 'ارتعاش غیرعادی', 'وضعیت عملکرد', 'major'),
        ..._point('connectionsAndFoundation', 'اتصالات، مهارها و فونداسیون', 'ایمنی و قابلیت اطمینان', 'major'),
        ..._point('guardsAndAccess', 'حفاظ‌ها و دسترسی ایمن', 'ایمنی و قابلیت اطمینان', 'critical'),
        ..._point('indicatorsAndAlarms', 'نشان‌دهنده‌ها و آلارم‌ها', 'ایمنی و قابلیت اطمینان', 'major'),
      ],
    ),
    InspectionChecklistPreset(
      id: 'screw-compressor',
      code: 'INS-AIR-001',
      title: 'چک‌لیست بازرسی کمپرسور اسکرو',
      description:
          'الگوی تخصصی پایش کمپرسور اسکرو؛ مقادیر فشار، دما و اختلاف فشار باید با پلاک، دفترچه سازنده و حدود مصوب سایت تطبیق داده شوند.',
      applicableAssetTypeCodes: const ['SCREW-COMPRESSOR'],
      groups: const [
        {'code': 'condition', 'title': 'وضعیت عمومی و نشتی'},
        {'code': 'lubrication', 'title': 'روانکاری و فیلتراسیون'},
        {'code': 'performance', 'title': 'پارامترهای عملکردی'},
        {'code': 'protection', 'title': 'خنک‌کاری و حفاظت'},
      ],
      fields: [
        ..._point('compressorExternalLeaks', 'نشتی روغن، هوا و اتصالات', 'وضعیت عمومی و نشتی', 'critical'),
        ..._point('compressorOilCondition', 'سطح و وضعیت روغن', 'روانکاری و فیلتراسیون', 'critical'),
        ..._point('airFilterCondition', 'وضعیت فیلتر هوای ورودی', 'روانکاری و فیلتراسیون', 'major'),
        ..._point('separatorFilterCondition', 'وضعیت جداکننده روغن', 'روانکاری و فیلتراسیون', 'major'),
        ..._measurement('compressorWorkingPressure', 'فشار خروجی کمپرسور', 'performance', 'bar'),
        ..._measurement('compressorDischargeTemperature', 'دمای هوای خروجی', 'performance', '°C'),
        ..._measurement('compressorSeparatorDifferentialPressure', 'اختلاف فشار جداکننده روغن', 'performance', 'bar'),
        ..._measurement('compressorRunHours', 'کارکرد تجمعی کمپرسور', 'performance', 'h'),
        ..._point('compressorNoiseVibration', 'صدا و ارتعاش مجموعه', 'وضعیت عمومی و نشتی', 'major'),
        ..._point('compressorCooling', 'تهویه و خنک‌کاری', 'خنک‌کاری و حفاظت', 'major'),
        ..._point('compressorProtection', 'آلارم‌ها و تجهیزات حفاظتی', 'خنک‌کاری و حفاظت', 'critical'),
      ],
    ),
    InspectionChecklistPreset(
      id: 'centrifugal-pump',
      code: 'INS-PMP-001',
      title: 'چک‌لیست بازرسی پمپ سانتریفیوژ',
      description:
          'پایش وضعیت پمپ، آب‌بند، یاتاقان، کوپلینگ و پارامترهای مکش/دهش. حدود پذیرش وابسته به منحنی و مدارک همان پمپ است.',
      applicableAssetTypeCodes: const ['CENTRIFUGAL-PUMP'],
      groups: const [
        {'code': 'seal', 'title': 'آب‌بند و نشتی'},
        {'code': 'mechanical', 'title': 'مجموعه مکانیکی'},
        {'code': 'process', 'title': 'شرایط فرایندی'},
        {'code': 'safety', 'title': 'ایمنی'},
      ],
      fields: [
        ..._point('pumpSealLeakage', 'وضعیت آب‌بند و نشتی', 'آب‌بند و نشتی', 'critical'),
        ..._point('pumpBearingCondition', 'وضعیت یاتاقان و روانکاری', 'مجموعه مکانیکی', 'major'),
        ..._point('pumpVibration', 'ارتعاش پمپ و محرک', 'مجموعه مکانیکی', 'major'),
        ..._measurement('pumpSuctionPressure', 'فشار مکش', 'process', 'bar'),
        ..._measurement('pumpDischargePressure', 'فشار دهش', 'process', 'bar'),
        ..._measurement('pumpBearingTemperature', 'دمای یاتاقان', 'mechanical', '°C'),
        ..._point('pumpCouplingGuard', 'کوپلینگ، حفاظ و اتصالات', 'ایمنی', 'critical'),
        ..._point('pumpBaseFoundation', 'پایه و فونداسیون', 'ایمنی', 'major'),
      ],
    ),
    InspectionChecklistPreset(
      id: 'electric-motor',
      code: 'INS-MTR-001',
      title: 'چک‌لیست بازرسی الکتروموتور',
      description:
          'پایش ظاهری، تهویه، یاتاقان و قرائت‌های الکتریکی. بازرسی ترمینال و ارت فقط توسط فرد صلاحیت‌دار و پس از ایزوله‌سازی و اثبات بی‌برقی انجام شود.',
      applicableAssetTypeCodes: const ['ELECTRIC-MOTOR'],
      groups: const [
        {'code': 'condition', 'title': 'وضعیت ظاهری و خنک‌کاری'},
        {'code': 'mechanical', 'title': 'یاتاقان و ارتعاش'},
        {'code': 'electrical', 'title': 'پارامترهای الکتریکی'},
        {'code': 'safety', 'title': 'اتصالات و ایمنی'},
      ],
      fields: [
        ..._point('motorBodyCondition', 'بدنه و آثار داغ‌شدگی', 'وضعیت ظاهری و خنک‌کاری', 'major'),
        ..._point('motorCooling', 'مسیر تهویه و خنک‌کاری', 'وضعیت ظاهری و خنک‌کاری', 'major'),
        ..._point('motorBearingNoise', 'صدا و وضعیت یاتاقان', 'یاتاقان و ارتعاش', 'major'),
        ..._measurement('motorBearingTemperature', 'دمای یاتاقان', 'mechanical', '°C'),
        ..._point('motorVibration', 'ارتعاش موتور', 'یاتاقان و ارتعاش', 'major'),
        ..._measurement('motorPhaseCurrent', 'جریان هر فاز', 'electrical', 'A'),
        ..._measurement('motorTerminalVoltage', 'ولتاژ تغذیه', 'electrical', 'V'),
        ..._point('motorTerminalsGrounding', 'ترمینال، کابل و اتصال زمین', 'اتصالات و ایمنی', 'critical'),
      ],
    ),
    InspectionChecklistPreset(
      id: 'gearbox',
      code: 'INS-GBX-001',
      title: 'چک‌لیست بازرسی گیربکس صنعتی',
      description:
          'پایش نشتی، روغن‌کاری، وضعیت یاتاقان، ارتعاش و اتصالات گیربکس؛ مقادیر پذیرش باید با نوع گیربکس و دستورالعمل سازنده تطبیق داده شوند.',
      applicableAssetTypeCodes: const ['GEARBOX'],
      groups: const [
        {'code': 'lubrication', 'title': 'روانکاری و آب‌بندی'},
        {'code': 'mechanical', 'title': 'مجموعه مکانیکی'},
        {'code': 'performance', 'title': 'اندازه‌گیری و عملکرد'},
        {'code': 'safety', 'title': 'اتصالات و ایمنی'},
      ],
      fields: [
        ..._point('gearboxOilLeakage', 'نشتی روغن و آب‌بندی پوسته', 'lubrication', 'critical'),
        ..._point('gearboxOilLevelCondition', 'سطح و وضعیت روغن', 'lubrication', 'critical'),
        ..._point('gearboxBreather', 'هواکش و فیلتر تنفسی', 'lubrication', 'major'),
        ..._point('gearboxBearingNoise', 'صدای یاتاقان و چرخ‌دنده', 'مجموعه مکانیکی', 'major'),
        ..._measurement('gearboxBearingTemperature', 'دمای یاتاقان گیربکس', 'performance', '°C'),
        ..._measurement('gearboxOilTemperature', 'دمای روغن گیربکس', 'performance', '°C'),
        ..._measurement('gearboxVibration', 'ارتعاش گیربکس', 'performance', 'mm/s RMS'),
        ..._point('gearboxCouplingGuardFoundation', 'کوپلینگ، حفاظ و فونداسیون', 'اتصالات و ایمنی', 'critical'),
      ],
    ),
    InspectionChecklistPreset(
      id: 'industrial-fan',
      code: 'INS-FAN-001',
      title: 'چک‌لیست بازرسی فن صنعتی',
      description:
          'بازرسی پروانه، پوسته، یاتاقان، انتقال قدرت، لرزش و شرایط جریان هوا؛ حدود عملکرد باید از منحنی فن و مدارک سازنده گرفته شوند.',
      applicableAssetTypeCodes: const ['INDUSTRIAL-FAN'],
      groups: const [
        {'code': 'condition', 'title': 'پروانه و پوسته'},
        {'code': 'mechanical', 'title': 'یاتاقان و انتقال قدرت'},
        {'code': 'performance', 'title': 'پارامترهای عملکردی'},
        {'code': 'safety', 'title': 'حفاظ‌ها و ایمنی'},
      ],
      fields: [
        ..._point('fanImpellerCondition', 'پروانه و آثار رسوب یا آسیب', 'condition', 'critical'),
        ..._point('fanInletOutlet', 'مسیر مکش و دهش', 'condition', 'major'),
        ..._point('fanBearingLubrication', 'یاتاقان و روانکاری', 'mechanical', 'major'),
        ..._point('fanDriveAndGuard', 'تسمه، کوپلینگ و حفاظ انتقال قدرت', 'safety', 'critical'),
        ..._measurement('fanVibration', 'ارتعاش فن و محرک', 'performance', 'mm/s RMS'),
        ..._measurement('fanBearingTemperature', 'دمای یاتاقان فن', 'performance', '°C'),
        ..._measurement('fanOutletStaticPressure', 'فشار استاتیک خروجی', 'performance', 'Pa'),
        ..._measurement('fanAirFlow', 'دبی هوای عبوری', 'performance', 'm³/h'),
      ],
    ),
    InspectionChecklistPreset(
      id: 'reciprocating-compressor',
      code: 'INS-AIR-002',
      title: 'چک‌لیست بازرسی کمپرسور پیستونی',
      description:
          'پایش روانکاری، نشتی، فیلتر مکش، مجموعه محرک و پارامترهای مراحل تراکم؛ مقادیر مرجع مختص مدل و آرایش کمپرسور هستند.',
      applicableAssetTypeCodes: const ['RECIPROCATING-COMPRESSOR'],
      groups: const [
        {'code': 'condition', 'title': 'وضعیت عمومی و نشتی'},
        {'code': 'lubrication', 'title': 'روانکاری و فیلتراسیون'},
        {'code': 'performance', 'title': 'مراحل تراکم و اندازه‌گیری'},
        {'code': 'protection', 'title': 'تخلیه و حفاظت'},
      ],
      fields: [
        ..._point('recipCompressorLeakage', 'نشتی شیرها، اتصالات و پکینگ', 'condition', 'critical'),
        ..._point('recipCompressorOil', 'سطح و وضعیت روغن کارتر', 'lubrication', 'critical'),
        ..._point('recipCompressorIntakeFilter', 'فیلتر مکش و مسیر ورودی', 'lubrication', 'major'),
        ..._point('recipCompressorDriveGuard', 'تسمه، فلایویل و حفاظ', 'condition', 'critical'),
        ..._measurement('recipCompressorInterstagePressure', 'فشار بین‌مرحله‌ای', 'performance', 'bar'),
        ..._measurement('recipCompressorDischargePressure', 'فشار نهایی دهش', 'performance', 'bar'),
        ..._measurement('recipCompressorDischargeTemperature', 'دمای دهش مرحله نهایی', 'performance', '°C'),
        ..._measurement('recipCompressorRunHours', 'ساعت‌کارکرد', 'performance', 'h'),
        ..._point('recipCompressorDrainProtection', 'تخلیه کندانس و حفاظت فشار', 'protection', 'critical'),
      ],
    ),
    InspectionChecklistPreset(
      id: 'air-dryer',
      code: 'INS-AIR-003',
      title: 'چک‌لیست بازرسی درایر هوای فشرده',
      description:
          'بازرسی درایر تبریدی یا جذبی، تخلیه کندانس، فیلترها و کیفیت هوای خروجی؛ محدوده نقطه شبنم طبق نیاز فرایند و سازنده تعیین شود.',
      applicableAssetTypeCodes: const ['AIR-DRYER'],
      groups: const [
        {'code': 'condition', 'title': 'وضعیت عمومی و نشتی'},
        {'code': 'filtration', 'title': 'فیلترها و تخلیه کندانس'},
        {'code': 'performance', 'title': 'کیفیت هوای خروجی'},
        {'code': 'protection', 'title': 'کنترل و حفاظت'},
      ],
      fields: [
        ..._point('dryerExternalCondition', 'وضعیت بدنه و نشتی', 'condition', 'major'),
        ..._point('dryerCondensateDrain', 'عملکرد تخلیه کندانس', 'filtration', 'major'),
        ..._point('dryerFilters', 'فیلترهای ورودی و خروجی', 'filtration', 'major'),
        ..._point('dryerCoolingOrRegeneration', 'خنک‌کاری یا احیای جاذب', 'performance', 'major'),
        ..._measurement('dryerPressureDewPoint', 'نقطه شبنم تحت فشار', 'performance', '°C'),
        ..._measurement('dryerDifferentialPressure', 'اختلاف فشار مجموعه فیلتر', 'performance', 'bar'),
        ..._point('dryerAlarmsAndControls', 'کنترلر، آلارم و وضعیت بهره‌برداری', 'protection', 'critical'),
      ],
    ),
    InspectionChecklistPreset(
      id: 'air-receiver',
      code: 'INS-AIR-004',
      title: 'چک‌لیست بازرسی مخزن هوای فشرده',
      description:
          'بازدید ظاهری مخزن، اتصالات، تخلیه، ابزار دقیق و مدارک بازرسی؛ آزمون‌ها و ارزیابی ضخامت باید توسط فرد صلاحیت‌دار و طبق مقررات محل انجام شوند.',
      applicableAssetTypeCodes: const ['AIR-RECEIVER'],
      groups: const [
        {'code': 'integrity', 'title': 'یکپارچگی و خوردگی'},
        {'code': 'fittings', 'title': 'متعلقات و اتصالات'},
        {'code': 'inspection', 'title': 'مدارک و اندازه‌گیری'},
        {'code': 'safety', 'title': 'ایمنی و حفاظت فشار'},
      ],
      fields: [
        ..._point('receiverShellCorrosion', 'پوسته، خوردگی و تغییر شکل', 'integrity', 'critical'),
        ..._point('receiverSupportsAndFoundation', 'پایه‌ها، مهارها و فونداسیون', 'integrity', 'major'),
        ..._point('receiverSafetyValveGauge', 'شیر اطمینان و فشارسنج', 'safety', 'critical'),
        ..._point('receiverDrainAndConnections', 'شیر تخلیه، نازل‌ها و اتصالات', 'fittings', 'major'),
        ..._measurement('receiverOperatingPressure', 'فشار کاری مخزن', 'inspection', 'bar'),
        ..._measurement('receiverShellThickness', 'ضخامت اندازه‌گیری‌شده پوسته', 'inspection', 'mm'),
        ..._point('receiverInspectionCertificate', 'پلاک، مدارک و موعد بازرسی', 'inspection', 'critical'),
      ],
    ),
  ];

  static InspectionChecklistPreset byId(String id) =>
      presets.firstWhere((preset) => preset.id == id);

  static List<Map<String, dynamic>> _point(
    String code,
    String label,
    String section,
    String severity,
  ) {
    final noteCode = code + 'Finding';
    return [
      {
        'code': code,
        'label': label,
        'dataType': 'enum',
        'options': inspectionStates,
        'required': true,
        'section': section,
        'severity': severity,
        'responseStyle': 'inspection-state',
        'noteField': noteCode,
        'noteRequiredFor': const ['نامطلوب'],
      },
      {
        'code': noteCode,
        'label': 'شرح عدم‌انطباق / اقدام پیشنهادی — $label',
        'dataType': 'text',
        'required': false,
        'section': section,
        'conditionalOnField': code,
        'conditionalOnValue': 'نامطلوب',
        'conditionalRequired': true,
      },
    ];
  }

  static List<Map<String, dynamic>> _measurement(
    String code,
    String label,
    String section,
    String unit,
  ) =>
      [
        {
          'code': code,
          'label': label,
          'dataType': 'decimal',
          'required': false,
          'section': section,
          'unit': unit,
          'responseStyle': 'measurement',
        },
      ];
}
