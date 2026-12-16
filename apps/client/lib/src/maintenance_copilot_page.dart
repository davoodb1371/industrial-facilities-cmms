import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'maintenance_intelligence.dart';

class MaintenanceCopilotPage extends StatefulWidget {
  const MaintenanceCopilotPage({
    super.key,
    required this.assets,
    required this.orders,
    required this.duePlans,
    required this.onDataChanged,
  });

  final List<Map<String, dynamic>> assets;
  final List<Map<String, dynamic>> orders;
  final List<Map<String, dynamic>> duePlans;
  final Future<void> Function() onDataChanged;

  @override
  State<MaintenanceCopilotPage> createState() => _MaintenanceCopilotPageState();
}

class _MaintenanceCopilotPageState extends State<MaintenanceCopilotPage> {
  static const _ink = Color(0xFF173642);
  static const _muted = Color(0xFF70858E);
  static const _teal = Color(0xFF0F7778);

  final _input = TextEditingController();
  final _scrollController = ScrollController();
  final List<_CopilotMessage> _messages = [];
  List<Map<String, dynamic>> _assets = [];
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _duePlans = [];
  bool _sending = false;
  bool _modelConfigured = false;

  MaintenanceInsightSnapshot get _snapshot => MaintenanceInsightSnapshot.build(
        assets: _assets,
        orders: _orders,
        duePlans: _duePlans,
      );

  @override
  void initState() {
    super.initState();
    DemoApiSession.sessionInvalidations.addListener(_onSessionInvalidated);
    _assets = List<Map<String, dynamic>>.from(widget.assets);
    _orders = List<Map<String, dynamic>>.from(widget.orders);
    _duePlans = List<Map<String, dynamic>>.from(widget.duePlans);
    final snapshot = _snapshot;
    _messages.add(_CopilotMessage(
      isUser: false,
      text: 'من دستیار نگهداری این سایت هستم. اطلاعاتی که اکنون در اختیار دارم: ' +
          snapshot.totalAssets.toString() + ' تجهیز فعال، ' +
          snapshot.totalOpenOrders.toString() + ' دستورکار باز و ' +
          snapshot.duePlanCount.toString() + ' برنامه PM در محدوده سررسید.\n\n' +
          'می‌توانم ریسک‌های قابل مشاهده را توضیح بدهم، صف تعمیرات را اولویت‌بندی کنم، برنامه‌های سررسید را مرور کنم، دستورکار PM واجد شرایط تولید کنم و پیش‌نویس دستورکار جدید را برای بازبینی و ثبت آماده کنم.\n\n' +
          'برای تصمیم‌های مهندسی، داده‌ای را که در سامانه ثبت نشده حدس نمی‌زنم.',
      source: 'موتور تصمیم‌یار',
    ));
  }

  @override
  void dispose() {
    DemoApiSession.sessionInvalidations.removeListener(_onSessionInvalidated);
    _input.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onSessionInvalidated() {
    if (!mounted) return;
    setState(() {
      _assets = [];
      _orders = [];
      _duePlans = [];
      _sending = false;
      _modelConfigured = false;
      _messages.add(_CopilotMessage(
        isUser: false,
        text: 'نشست ورود معتبر نیست یا منقضی شده است. داده‌های عملیاتی از این گفتگو پاک شدند؛ برای ادامه ابتدا دوباره وارد محیط کاری شوید.',
        source: 'وضعیت نشست',
      ));
    });
    _scrollToEnd();
  }

  Future<void> _send([String? suggestion]) async {
    final question = (suggestion ?? _input.text).trim();
    if (question.isEmpty || _sending) return;
    _input.clear();
    setState(() {
      _messages.add(_CopilotMessage(isUser: true, text: question));
      _sending = true;
    });
    _scrollToEnd();

    String answer;
    String source = 'موتور تصمیم‌یار';
    try {
      final result = await DemoApiSession.client.askMaintenanceAssistant(question);
      final fromModel = (result['source'] ?? 'rules').toString() == 'model';
      final remoteAnswer = (result['answer'] ?? '').toString().trim();
      answer = remoteAnswer.isNotEmpty
          ? remoteAnswer
          : _snapshot.answerLocally(question);
      source = fromModel
          ? 'تحلیل مدل هوش مصنوعی'
          : remoteAnswer.isNotEmpty
              ? 'موتور قواعد مهندسی سرور'
              : 'موتور تصمیم‌یار محلی';
      _modelConfigured = result['modelConfigured'] == true;
    } on ApiException catch (error) {
      if (error.statusCode == 401) {
        answer = 'نشست ورود معتبر نیست یا منقضی شده است. برای جلوگیری از نمایش پاسخ بر اساس اطلاعات قدیمی، دوباره وارد شوید.';
        source = 'احراز هویت';
      } else if (error.statusCode == 403) {
        answer = 'حساب فعلی برای دسترسی به این داده یا قابلیت مجوز ندارد.';
        source = 'سطح دسترسی';
      } else {
        answer = _snapshot.answerLocally(question);
        source = 'تحلیل محلی بر پایه داده‌های بارگذاری‌شده';
      }
    } catch (_) {
      answer = _snapshot.answerLocally(question);
      source = 'تحلیل محلی بر پایه داده‌های بارگذاری‌شده';
    }

    if (!mounted) return;
    setState(() {
      _messages.add(_CopilotMessage(isUser: false, text: answer, source: source));
      _sending = false;
    });
    _scrollToEnd();

    if (_isGenerateCommand(question)) {
      await _confirmGenerateDue();
    } else if (_isCreateWorkOrderCommand(question)) {
      await _confirmCreateWorkOrder(question);
    }
  }

  bool _isGenerateCommand(String value) {
    final q = value.toLowerCase();
    final mentionsDueWindow =
        q.contains('سررسید') ||
        q.contains('موعد رسیده') ||
        q.contains('due maintenance');
    final requestsGeneration =
        q.contains('تولید') ||
        q.contains('ایجاد') ||
        q.contains('اجرا');
    return mentionsDueWindow && requestsGeneration &&
        (q.contains('دستورکار') || q.contains('برنامه') || q.contains('pm'));
  }

  bool _isCreateWorkOrderCommand(String value) {
    final q = value.toLowerCase();
    final explicitAction =
        q.contains('ثبت کن') || q.contains('ایجاد کن') || q.contains('بساز');
    return q.contains('دستورکار') && explicitAction &&
        !_isGenerateCommand(q);
  }

  String _suggestWorkOrderTitle(String command) {
    var title = command.trim();
    const removablePhrases = [
      'لطفاً',
      'لطفا',
      'یک دستورکار',
      'دستورکار جدید',
      'دستورکار',
      'ثبت کن',
      'ایجاد کن',
      'بساز',
      'لطفاً ایجاد',
      'برای',
    ];
    for (final phrase in removablePhrases) {
      title = title.replaceAll(phrase, ' ');
    }
    title = title.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (title.startsWith('اصلاحی')) {
      title = title.replaceFirst('اصلاحی', 'تعمیر اصلاحی');
    }
    if (title.startsWith('پیشگیرانه')) {
      title = title.replaceFirst('پیشگیرانه', 'نگهداری پیشگیرانه');
    }
    if (title.isEmpty) title = 'بررسی و رسیدگی به درخواست تعمیراتی';
    return title.length > 180 ? title.substring(0, 180) : title;
  }

  Future<void> _confirmCreateWorkOrder(String command) async {
    if (DemoApiSession.bearerToken.isEmpty ||
        DemoApiSession.offlineReadOnlyMode) {
      _appendSystem(
        'برای ثبت دستورکار، اتصال زنده و مجوز ایجاد دستورکار لازم است. '
        'در حالت آفلاین فقط تحلیل و مشاهده مجاز است.',
      );
      return;
    }

    List<Map<String, dynamic>> sites;
    List<Map<String, dynamic>> assets;
    setState(() => _sending = true);
    try {
      final api = DemoApiSession.client;
      final results = await Future.wait([
        api.listSites(),
        api.listAssetRegistry(),
      ]);
      sites = results[0];
      assets = results[1];
    } catch (error) {
      _appendSystem('برای آماده‌سازی دستورکار، دریافت سایت‌ها و تجهیزات ناموفق بود: ' + error.toString());
      return;
    } finally {
      if (mounted) setState(() => _sending = false);
    }

    if (!mounted) return;
    if (sites.isEmpty) {
      _appendSystem('هیچ سایت فعالی در این tenant ثبت نشده است؛ ابتدا سایت را تعریف کن.');
      return;
    }

    final q = command.toLowerCase();
    final matchingAssets = assets.where((asset) {
      final code = (asset['code'] ?? '').toString().trim().toLowerCase();
      return code.length >= 3 && q.contains(code);
    }).toList(growable: false);
    String? selectedAssetId =
        matchingAssets.length == 1 ? matchingAssets.single['id'].toString() : null;
    String selectedSiteId = sites.first['id'].toString();
    if (selectedAssetId != null) {
      final matched = matchingAssets.single;
      final matchedSiteId = (matched['siteId'] ?? '').toString();
      if (sites.any((site) => site['id'].toString() == matchedSiteId)) {
        selectedSiteId = matchedSiteId;
      } else {
        selectedAssetId = null;
      }
    }

    final title = TextEditingController(text: _suggestWorkOrderTitle(command));
    final description = TextEditingController(text: command);
    var type = q.contains('اضطراری') || q.contains('emergency')
        ? 'emergency'
        : q.contains('اورهال')
            ? 'overhaul'
            : q.contains('بازرسی')
                ? 'inspection'
                : q.contains('پیشگیرانه') || q.contains(' pm ')
                    ? 'preventive'
                    : 'corrective';
    var priority = q.contains('اولویت بحرانی') || q.contains('بحرانی') ||
            q.contains('critical') || q.contains('اضطراری') || q.contains('فوری')
        ? 'critical'
        : q.contains('اولویت زیاد') || q.contains('اولویت بالا') ||
                q.contains('زیاد') || q.contains('high')
            ? 'high'
            : q.contains('اولویت کم') || q.contains('اولویت پایین') ||
                    q.contains('low')
                ? 'low'
                : 'medium';

    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('بازبینی و تأیید دستورکار جدید'),
            content: SizedBox(
              width: 540,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F5F6),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'دستیار فقط پیش‌نویس را آماده کرده است. قبل از ثبت، عنوان، سایت، تجهیز و اولویت را بررسی کن.',
                        style: TextStyle(fontSize: 10, height: 1.7, color: _muted),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: title,
                      decoration: const InputDecoration(
                        labelText: 'عنوان دستورکار *',
                        hintText: 'مثلاً: بررسی نشتی مکانیکال سیل پمپ',
                      ),
                    ),
                    const SizedBox(height: 9),
                    TextField(
                      controller: description,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(labelText: 'شرح و زمینه درخواست'),
                    ),
                    const SizedBox(height: 9),
                    DropdownButtonFormField<String>(
                      initialValue: selectedSiteId,
                      decoration: const InputDecoration(labelText: 'سایت'),
                      items: sites.map((site) => DropdownMenuItem<String>(
                        value: site['id'].toString(),
                        child: Text((site['name'] ?? site['code'] ?? 'سایت').toString()),
                      )).toList(),
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() {
                          selectedSiteId = value;
                          if (selectedAssetId != null &&
                              !assets.any((asset) =>
                                  asset['id'].toString() == selectedAssetId &&
                                  asset['siteId'].toString() == selectedSiteId)) {
                            selectedAssetId = null;
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 9),
                    DropdownButtonFormField<String?>(
                      initialValue: selectedAssetId,
                      decoration: const InputDecoration(labelText: 'تجهیز مرتبط (اختیاری)'),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('بدون اتصال به تجهیز'),
                        ),
                        ...assets.where((asset) =>
                            asset['siteId'].toString() == selectedSiteId).map((asset) =>
                              DropdownMenuItem<String?>(
                                value: asset['id'].toString(),
                                child: Text(
                                  (asset['code'] ?? '').toString() + ' — ' +
                                  (asset['name'] ?? '').toString(),
                                ),
                              )),
                      ],
                      onChanged: (value) => setDialogState(() => selectedAssetId = value),
                    ),
                    const SizedBox(height: 9),
                    DropdownButtonFormField<String>(
                      initialValue: type,
                      decoration: const InputDecoration(labelText: 'نوع کار'),
                      items: const [
                        DropdownMenuItem(value: 'corrective', child: Text('تعمیر اصلاحی')),
                        DropdownMenuItem(value: 'preventive', child: Text('پیشگیرانه')),
                        DropdownMenuItem(value: 'inspection', child: Text('بازرسی')),
                        DropdownMenuItem(value: 'emergency', child: Text('اضطراری')),
                        DropdownMenuItem(value: 'overhaul', child: Text('اورهال')),
                      ],
                      onChanged: (value) {
                        if (value != null) setDialogState(() => type = value);
                      },
                    ),
                    const SizedBox(height: 9),
                    DropdownButtonFormField<String>(
                      initialValue: priority,
                      decoration: const InputDecoration(labelText: 'اولویت'),
                      items: const [
                        DropdownMenuItem(value: 'low', child: Text('کم')),
                        DropdownMenuItem(value: 'medium', child: Text('متوسط')),
                        DropdownMenuItem(value: 'high', child: Text('زیاد')),
                        DropdownMenuItem(value: 'critical', child: Text('بحرانی')),
                      ],
                      onChanged: (value) {
                        if (value != null) setDialogState(() => priority = value);
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('بازگشت'),
              ),
              FilledButton.icon(
                onPressed: () {
                  if (title.text.trim().isEmpty) return;
                  Navigator.pop(dialogContext, {
                    'workOrderNumber': 'WO-' +
                        DateTime.now().toUtc().microsecondsSinceEpoch.toString(),
                    'siteId': selectedSiteId,
                    'assetId': selectedAssetId,
                    'title': title.text.trim(),
                    'description': description.text.trim().isEmpty
                        ? null
                        : description.text.trim(),
                    'workOrderType': type,
                    'priority': priority,
                    'scheduledStartAtUtc': null,
                    'dueAtUtc': null,
                  });
                },
                icon: const Icon(Icons.check_circle_outline_rounded),
                label: const Text('تأیید و ثبت دستورکار'),
              ),
            ],
          ),
        ),
      ),
    );
    title.dispose();
    description.dispose();
    if (body == null || !mounted) return;

    setState(() => _sending = true);
    try {
      await DemoApiSession.client.createWorkOrder(body);
      await _refreshData();
      _appendSystem(
        'دستورکار ' + body['workOrderNumber'].toString() +
        ' با موفقیت ثبت شد. رکورد با وضعیت «باز» ایجاد شد؛ تخصیص نیروی اجرایی و برنامه‌ریزی زمان باید در گردش‌کار مربوط انجام شود.',
      );
    } catch (error) {
      _appendSystem('ثبت دستورکار انجام نشد: ' + error.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _confirmGenerateDue() async {
    final snapshot = _snapshot;
    if (snapshot.autoGenerationEligibleCount == 0) {
      _appendSystem('هیچ برنامه سررسیدشده‌ای با گزینه تولید خودکار فعال پیدا نشد؛ برنامه PM را بازبینی کن.');
      return;
    }
    if (!DemoApiSession.offlineReadOnlyMode && DemoApiSession.bearerToken.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('تأیید تولید دستورکار'),
            content: Text(
              'درخواست تولید دستورکار برای برنامه‌های واجد شرایط ثبت شد. فقط برنامه‌های فعال با گزینه تولید خودکار روشن و موعد رسیده وارد فرایند می‌شوند. برنامه‌های قبلاً تولیدشده دوباره تکرار نمی‌شوند.\n\nتعداد برنامه‌های نزدیک موعد: ' +
                  snapshot.duePlanCount.toString() +
                  '\nتعداد عقب‌افتاده: ' +
                  snapshot.overduePlans.length.toString() +
                  '\n\nتأیید می‌کنی؟',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('لغو')),
              FilledButton.icon(onPressed: () => Navigator.pop(dialogContext, true), icon: const Icon(Icons.play_arrow_rounded), label: const Text('تأیید و اجرا')),
            ],
          ),
        ),
      );
      if (confirmed != true || !mounted) return;
      setState(() => _sending = true);
      try {
        final response = await DemoApiSession.client.generateDue();
        final count = (response['generatedCount'] as num?)?.toInt() ?? 0;
        await _refreshData();
        _appendSystem(count == 0
            ? 'عملیات انجام شد؛ دستورکار جدیدی ایجاد نشد. احتمالاً برنامه واجد شرایطی نمانده یا رویداد آن قبلاً تولید شده است.'
            : 'عملیات با موفقیت انجام شد. ' + count.toString() + ' دستورکار جدید تولید و به برنامه‌های PM مربوط متصل شد.');
      } catch (error) {
        _appendSystem('عملیات انجام نشد: ' + error.toString());
      } finally {
        if (mounted) setState(() => _sending = false);
      }
    } else {
      _appendSystem('برای اجرای این عملیات، اتصال API و مجوز نوشتن لازم است. در حالت آفلاین فقط می‌توان گزارش‌ها را مشاهده کرد.');
    }
  }

  Future<void> _refreshData() async {
    try {
      DemoApiSession.beginReadCycle();
      final api = DemoApiSession.client;
      final results = await Future.wait([
        api.listAssetRegistry(),
        api.listWorkOrders(),
        api.listDuePlans(),
      ]);
      if (!mounted) return;
      setState(() {
        _assets = results[0];
        _orders = results[1];
        _duePlans = results[2];
      });
    } catch (error) {
      _appendSystem(
        'عملیات ثبت شد، اما تازه‌سازی خلاصه داده‌ها کامل نشد. '
        'از دکمه همگام‌سازی داشبورد استفاده کن. جزئیات: ' + error.toString(),
      );
    }
    await widget.onDataChanged();
  }

  void _appendSystem(String text) {
    if (!mounted) return;
    setState(() => _messages.add(_CopilotMessage(isUser: false, text: text, source: 'گردش‌کار اجرایی')));
    _scrollToEnd();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF4F6F8),
          appBar: AppBar(
            backgroundColor: Colors.white,
            foregroundColor: _ink,
            elevation: 0,
            titleSpacing: 4,
            title: Row(
              children: [
                Container(
                  width: 37,
                  height: 37,
                  decoration: BoxDecoration(color: const Color(0xFFE5F3F0), borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.auto_awesome_rounded, color: _teal, size: 20),
                ),
                const SizedBox(width: 10),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('دستیار هوشمند نگهداری', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
                    SizedBox(height: 3),
                    Text('تحلیل داده و اقدام کنترل‌شده', style: TextStyle(fontSize: 9, color: _muted)),
                  ],
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 14),
                child: _statusChip(),
              ),
            ],
          ),
          body: Column(
            children: [
              _capabilityPanel(),
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
                  itemCount: _messages.length + (_sending ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (_sending && index == _messages.length) return _typingBubble();
                    return _messageBubble(_messages[index]);
                  },
                ),
              ),
              _composer(),
            ],
          ),
        ),
      );

  Widget _statusChip() {
    final isOffline = DemoApiSession.offlineReadOnlyMode;
    final label = _modelConfigured ? 'مدل پیکربندی‌شده' : 'تحلیل محلی فعال';
    final color = _modelConfigured ? const Color(0xFF21866E) : const Color(0xFF9A743A);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(20)),
      child: Text(
        isOffline ? 'حالت آفلاین' : label,
        style: TextStyle(color: isOffline ? const Color(0xFF8A6A39) : color, fontSize: 8.5, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _capabilityPanel() => Container(
        width: double.infinity,
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(15, 5, 15, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'از داده‌های عملیاتی سؤال کن یا یک کار مشخص را درخواست بده.',
              style: TextStyle(color: _ink, fontSize: 10, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _promptChip('کدام تجهیزات پرریسک‌اند؟'),
                  _promptChip('چه PMهایی عقب افتاده‌اند؟'),
                  _promptChip('دستورکارهای بدون مسئول کدام‌اند؟'),
                  _promptChip('دستورکارهای سررسید را تولید کن'),
                  _promptChip('یک دستورکار اصلاحی جدید ثبت کن'),
                  _promptChip('کدام شناسنامه‌ها ناقص‌اند؟'),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _promptChip(String prompt) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 7),
        child: ActionChip(
          label: Text(prompt, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700)),
          backgroundColor: const Color(0xFFF2F7F7),
          side: const BorderSide(color: Color(0xFFDCE9E8)),
          onPressed: _sending ? null : () => _send(prompt),
        ),
      );

  Widget _messageBubble(_CopilotMessage message) {
    final alignment = message.isUser ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd;
    final background = message.isUser ? const Color(0xFFE5F0F2) : Colors.white;
    final border = message.isUser ? const Color(0xFFD8E5E8) : const Color(0xFFE6ECEF);
    const foreground = _ink;
    return Align(
      alignment: alignment,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 760),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
          boxShadow: const [BoxShadow(color: Color(0x050D3142), blurRadius: 12, offset: Offset(0, 3))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!message.isUser && message.source != null) ...[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.auto_awesome_rounded, size: 13, color: _teal),
                  const SizedBox(width: 6),
                  Text(message.source!, style: const TextStyle(color: _teal, fontSize: 8.5, fontWeight: FontWeight.w900)),
                ],
              ),
              const SizedBox(height: 8),
            ],
            SelectableText(
              message.text,
              style: const TextStyle(color: foreground, fontSize: 10.5, height: 1.9),
            ),
          ],
        ),
      ),
    );
  }

  Widget _typingBubble() => Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFFE6ECEF))),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: 9),
              Text('در حال تحلیل داده‌ها...', style: TextStyle(color: _muted, fontSize: 9)),
            ],
          ),
        ),
      );

  Widget _composer() => Container(
        padding: EdgeInsets.fromLTRB(13, 12, 13, 12 + MediaQuery.of(context).viewInsets.bottom),
        decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFE3EAED)))),
        child: SafeArea(
          top: false,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    hintText: 'مثلاً: اولویت تعمیرات امروز را مشخص کن...',
                    hintStyle: const TextStyle(fontSize: 10, color: Color(0xFF9AABB2)),
                    filled: true,
                    fillColor: const Color(0xFFF5F8F9),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              SizedBox(
                height: 47,
                width: 48,
                child: FilledButton(
                  onPressed: _sending ? null : () => _send(),
                  style: FilledButton.styleFrom(backgroundColor: _teal, padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  child: const Icon(Icons.send_rounded, size: 19),
                ),
              ),
            ],
          ),
        ),
      );
}

class _CopilotMessage {
  const _CopilotMessage({required this.isUser, required this.text, this.source});
  final bool isUser;
  final String text;
  final String? source;
}
