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
        ..._point(
          'bodyCondition',
          'بدنه، پوشش و خوردگی',
          'وضعیت ظاهری و محیطی',
          'بدنه، پایه و پوشش را از نظر ترک، تغییر شکل، خوردگی یا آسیب قابل مشاهده بررسی کنید.',
          'نبود آسیب مؤثر بر استحکام یا عملکرد؛ موارد خارج از محدوده باید ثبت و ارجاع شوند.',
          'major',
        ),
        ..._point(
          'externalLeakage',
          'نشتی سیال، روغن یا هوا',
          'وضعیت ظاهری و محیطی',
          'مسیرهای قابل مشاهده، اتصالات و اطراف تجهیز را برای نشتی بررسی کنید.',
          'عدم وجود نشتی فعال؛ نوع سیال، محل و گستره نشتی در صورت مشاهده ثبت شود.',
          'critical',
        ),
        ..._point(
          'abnormalNoise',
          'صدای غیرعادی',
          'وضعیت عملکرد',
          'در شرایط کاری مجاز، صدای تجهیز را با وضعیت عادی شناخته‌شده مقایسه کنید.',
          'صدای غیرعادی، ضربه، ساییدگی یا تغییر ناگهانی باید به‌عنوان یافته ثبت شود.',
          'major',
        ),
        ..._point(
          'abnormalVibration',
          'ارتعاش غیرعادی',
          'وضعیت عملکرد',
          'ارتعاش را در نقاط مجاز و با روش اندازه‌گیری مصوب بررسی کنید.',
          'معیار پذیرش باید از استاندارد سایت، کلاس تجهیز یا دستورالعمل سازنده گرفته شود.',
          'major',
        ),
        ..._point(
          'connectionsAndFoundation',
          'اتصالات، مهارها و فونداسیون',
          'ایمنی و قابلیت اطمینان',
          'وضعیت ظاهری پیچ‌ها، تکیه‌گاه‌ها، مهارها و فونداسیون را بررسی کنید؛ بازکردن حفاظ یا دستکاری تجهیز نیازمند ایزوله‌سازی و مجوز است.',
          'نبود شل‌شدگی، شکستگی یا جابه‌جایی قابل مشاهده.',
          'major',
        ),
        ..._point(
          'guardsAndAccess',
          'حفاظ‌ها و دسترسی ایمن',
          'ایمنی و قابلیت اطمینان',
          'وجود و سلامت حفاظ‌ها، برچسب‌های هشدار و مسیر دسترسی ایمن را بررسی کنید.',
          'حفاظ‌ها و علائم ایمنی باید کامل و در محل صحیح باشند.',
          'critical',
        ),
        ..._point(
          'indicatorsAndAlarms',
          'نشان‌دهنده‌ها و آلارم‌ها',
          'ایمنی و قابلیت اطمینان',
          'نمایشگرها، چراغ‌های وضعیت و سوابق آلارم را طبق دستورالعمل بهره‌برداری مرور کنید.',
          'مقادیر و وضعیت‌ها باید با محدوده مصوب بهره‌برداری سازگار باشند؛ حدود عددی برای هر تجهیز جداگانه تعیین شود.',
          'major',
        ),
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
        ..._point(
          'compressorExternalLeaks',
          'نشتی روغن، هوا و اتصالات',
          'وضعیت عمومی و نشتی',
          'بدنه، اتصالات، شیلنگ‌ها، مسیر تخلیه و اطراف کمپرسور را از نظر نشتی بررسی کنید.',
          'نبود نشتی فعال؛ محل و نوع نشتی احتمالی باید مستند شود.',
          'critical',
        ),
        ..._point(
          'compressorOilCondition',
          'سطح و وضعیت روغن',
          'روانکاری و فیلتراسیون',
          'سطح و وضعیت روغن را طبق روش و نشانگر توصیه‌شده سازنده بررسی کنید.',
          'سطح در محدوده مجاز سازنده و روغن از نظر آلودگی یا تغییر غیرعادی بررسی شده باشد.',
          'critical',
        ),
        ..._point(
          'airFilterCondition',
          'وضعیت فیلتر هوای ورودی',
          'روانکاری و فیلتراسیون',
          'نشانگر گرفتگی یا وضعیت فیلتر مکش را بدون بازکردن تجهیز در حالت ناایمن بررسی کنید.',
          'وضعیت فیلتر مطابق شاخص تعویض و محدودیت افت فشار اعلام‌شده توسط سازنده باشد.',
          'major',
        ),
        ..._point(
          'separatorFilterCondition',
          'وضعیت جداکننده روغن',
          'روانکاری و فیلتراسیون',
          'نشانگر یا مقدار اختلاف فشار جداکننده را با حد مجاز سازنده مقایسه کنید.',
          'حد مجاز وابسته به مدل و سازنده است؛ مقدار مرجع باید در مشخصات تجهیز درج شود.',
          'major',
        ),
        ..._measurement(
          'compressorWorkingPressure',
          'فشار خروجی کمپرسور',
          'performance',
          'فشار خروجی را از نمایشگر یا ابزار کالیبره‌شده ثبت کنید.',
          'bar',
          'محدوده پذیرش را از پلاک، دفترچه سازنده و set-point مصوب سایت وارد کنید.',
        ),
        ..._measurement(
          'compressorDischargeTemperature',
          'دمای هوای خروجی',
          'performance',
          'دمای خروجی را در شرایط پایدار و با ابزار مجاز ثبت کنید.',
          '°C',
          'حد پذیرش بر اساس مدل کمپرسور و شرایط محیطی از مستندات سازنده تعیین شود.',
        ),
        ..._measurement(
          'compressorSeparatorDifferentialPressure',
          'اختلاف فشار جداکننده روغن',
          'performance',
          'مقدار اختلاف فشار را از نشانگر یا ابزار اندازه‌گیری معتبر بخوانید.',
          'bar',
          'حد تعویض/پذیرش مخصوص مدل سازنده است؛ مقدار عددی عمومی اعمال نشود.',
        ),
        ..._measurement(
          'compressorRunHours',
          'کارکرد تجمعی کمپرسور',
          'performance',
          'عدد ساعت‌کارکرد را از شمارنده ثبت کنید.',
          'h',
          'با آخرین ثبت کارکرد و برنامه سرویس تطبیق داده شود.',
        ),
        ..._point(
          'compressorNoiseVibration',
          'صدا و ارتعاش مجموعه',
          'وضعیت عمومی و نشتی',
          'در وضعیت کاری مجاز، صدا و ارتعاش غیرعادی بدنه و مجموعه محرک را بررسی کنید.',
          'هر تغییر نسبت به baseline ثبت‌شده یا حدود ارتعاش سازنده نیازمند بررسی است.',
          'major',
        ),
        ..._point(
          'compressorCooling',
          'تهویه و خنک‌کاری',
          'خنک‌کاری و حفاظت',
          'تمیزی مسیر هوا، کولر و فضای تهویه را از بیرون بررسی کنید.',
          'مسیرهای ورودی و خروجی هوا مسدود نباشند و آثار داغ‌شدگی غیرعادی دیده نشود.',
          'major',
        ),
        ..._point(
          'compressorProtection',
          'آلارم‌ها و تجهیزات حفاظتی',
          'خنک‌کاری و حفاظت',
          'وضعیت آلارم‌ها و سوابق trip را مرور کنید. آزمون عملکردی فقط طبق روش مصوب و شرایط ایمن انجام شود.',
          'هیچ آلارم فعال یا حفاظت معیوبِ بدون تعیین تکلیف باقی نماند.',
          'critical',
        ),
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
        ..._point(
          'pumpSealLeakage',
          'وضعیت آب‌بند و نشتی',
          'آب‌بند و نشتی',
          'محفظه آب‌بند، گلند یا سیل مکانیکی و مسیر تخلیه را مشاهده کنید.',
          'نشتی باید در محدوده مجاز نوع آب‌بند و دستورالعمل سازنده باشد؛ نشتی غیرعادی ثبت شود.',
          'critical',
        ),
        ..._point(
          'pumpBearingCondition',
          'وضعیت یاتاقان و روانکاری',
          'مجموعه مکانیکی',
          'صدای یاتاقان، وضعیت روانکار و نشانه‌های داغ‌شدگی را بررسی کنید.',
          'نبود صدای غیرعادی، روانکار نامناسب یا آثار داغ‌شدگی.',
          'major',
        ),
        ..._point(
          'pumpVibration',
          'ارتعاش پمپ و محرک',
          'مجموعه مکانیکی',
          'ارتعاش را در نقاط اندازه‌گیری تعریف‌شده و با ابزار کالیبره ثبت کنید.',
          'حد پذیرش طبق کلاس پمپ، استاندارد سایت و baseline تجهیز تعیین شود.',
          'major',
        ),
        ..._measurement(
          'pumpSuctionPressure',
          'فشار مکش',
          'process',
          'فشار مکش را در شرایط پایدار ثبت کنید.',
          'bar',
          'با شرایط طراحی و محدوده مجاز فرایندی مقایسه شود.',
        ),
        ..._measurement(
          'pumpDischargePressure',
          'فشار دهش',
          'process',
          'فشار دهش را در شرایط پایدار ثبت کنید.',
          'bar',
          'با منحنی پمپ، نقطه کار و محدوده مجاز سیستم مقایسه شود.',
        ),
        ..._measurement(
          'pumpBearingTemperature',
          'دمای یاتاقان',
          'mechanical',
          'دمای یاتاقان را در محل و شرایط تعریف‌شده ثبت کنید.',
          '°C',
          'حد پذیرش باید از سازنده یا دستورالعمل مصوب تجهیز گرفته شود.',
        ),
        ..._point(
          'pumpCouplingGuard',
          'کوپلینگ، حفاظ و اتصالات',
          'ایمنی',
          'وضعیت ظاهری کوپلینگ، پیچ‌ها و حفاظ را از محل امن بررسی کنید؛ بازکردن حفاظ فقط پس از ایزوله‌سازی مجاز است.',
          'حفاظ کامل و محکم باشد و شل‌شدگی یا آسیب قابل مشاهده وجود نداشته باشد.',
          'critical',
        ),
        ..._point(
          'pumpBaseFoundation',
          'پایه و فونداسیون',
          'ایمنی',
          'پایه، انکربولت‌ها و نشانه‌های جابه‌جایی یا ترک را بررسی کنید.',
          'نبود شل‌شدگی، ترک یا جابه‌جایی غیرمجاز.',
          'major',
        ),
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
        ..._point(
          'motorBodyCondition',
          'بدنه و آثار داغ‌شدگی',
          'وضعیت ظاهری و خنک‌کاری',
          'بدنه را از نظر تغییر رنگ، ترک، خوردگی، بوی سوختگی و آسیب ظاهری مشاهده کنید.',
          'نبود آثار داغ‌شدگی یا آسیب غیرعادی.',
          'major',
        ),
        ..._point(
          'motorCooling',
          'مسیر تهویه و خنک‌کاری',
          'وضعیت ظاهری و خنک‌کاری',
          'مسیر هوای خنک‌کننده، فن و پره‌ها را از نظر گرفتگی بررسی کنید.',
          'جریان هوای خنک‌کننده مسدود نباشد و فن آسیب‌دیده نباشد.',
          'major',
        ),
        ..._point(
          'motorBearingNoise',
          'صدا و وضعیت یاتاقان',
          'یاتاقان و ارتعاش',
          'صدای یاتاقان و نشانه‌های روانکاری نامناسب را بررسی کنید.',
          'نبود صدای ساییدگی، ضربه یا داغ‌شدگی غیرعادی.',
          'major',
        ),
        ..._measurement(
          'motorBearingTemperature',
          'دمای یاتاقان',
          'mechanical',
          'دمای یاتاقان را در محل ثابت و شرایط قابل تکرار ثبت کنید.',
          '°C',
          'محدوده بر اساس نوع یاتاقان، سازنده و روش اندازه‌گیری تعیین شود.',
        ),
        ..._point(
          'motorVibration',
          'ارتعاش موتور',
          'یاتاقان و ارتعاش',
          'ارتعاش را در نقاط تعریف‌شده و با ابزار کالیبره اندازه‌گیری کنید.',
          'حد مجاز طبق استاندارد مربوط و کلاس ماشین دوار تعیین شود.',
          'major',
        ),
        ..._measurement(
          'motorPhaseCurrent',
          'جریان هر فاز',
          'electrical',
          'جریان فازها را توسط فرد مجاز و با ابزار مناسب ثبت کنید.',
          'A',
          'با جریان نامی پلاک، بار واقعی و عدم‌تعادل مجاز سازنده مقایسه شود.',
        ),
        ..._measurement(
          'motorTerminalVoltage',
          'ولتاژ تغذیه',
          'electrical',
          'ولتاژ فازها را طبق رویه ایمن اندازه‌گیری ثبت کنید.',
          'V',
          'با ولتاژ نامی پلاک و حدود مجاز شبکه مقایسه شود.',
        ),
        ..._point(
          'motorTerminalsGrounding',
          'ترمینال، کابل و اتصال زمین',
          'اتصالات و ایمنی',
          'بازرسی داخل جعبه ترمینال و اتصال زمین فقط پس از قطع، قفل‌گذاری، برچسب‌گذاری و اثبات بی‌برقی انجام شود.',
          'نبود آثار شل‌شدگی، داغ‌شدگی یا آسیب عایقی؛ اتصال زمین مطابق نقشه و استاندارد سایت باشد.',
          'critical',
        ),
      ],
    ),
  ];

  static InspectionChecklistPreset byId(String id) =>
      presets.firstWhere((preset) => preset.id == id);

  static List<Map<String, dynamic>> _point(
    String code,
    String label,
    String section,
    String instruction,
    String acceptanceCriteria,
    String severity,
  ) {
    final noteCode = '\${code}Finding';
    return [
      {
        'code': code,
        'label': label,
        'dataType': 'enum',
        'options': inspectionStates,
        'required': true,
        'section': section,
        'instruction': instruction,
        'acceptanceCriteria': acceptanceCriteria,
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
    String instruction,
    String unit,
    String acceptanceCriteria,
  ) =>
      [
        {
          'code': code,
          'label': label,
          'dataType': 'decimal',
          'required': false,
          'section': section,
          'instruction': instruction,
          'unit': unit,
          'acceptanceCriteria': acceptanceCriteria,
          'responseStyle': 'measurement',
        },
      ];
}
