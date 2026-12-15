import 'package:material_ui/material_ui.dart';

import 'api_client.dart';

class MaintenanceAssistantPage extends StatefulWidget {
  const MaintenanceAssistantPage({super.key});

  @override
  State<MaintenanceAssistantPage> createState() =>
      _MaintenanceAssistantPageState();
}

class _MaintenanceAssistantPageState extends State<MaintenanceAssistantPage> {
  final _messageController = TextEditingController();
  final _baseUrlController = TextEditingController(
    text: DemoApiSession.baseUrl,
  );
  final _tokenController = TextEditingController();
  final _scrollController = ScrollController();

  final List<_AssistantMessage> _messages = [];
  bool _ready = false;
  bool _loading = false;
  String? _source;
  String? _model;

  static const _quickPrompts = <String>[
    'سه اولویت مهم امروز چیست؟',
    'کدام PMها نیازمند اقدام هستند؟',
    'دستورکارهای بحرانی و تخصیص‌نیافته را بررسی کن.',
    'یک برنامه پیشنهادی برای هفته آینده تهیه کن.',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreSession());
  }

  @override
  void dispose() {
    _messageController.dispose();
    _baseUrlController.dispose();
    _tokenController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _restoreSession() async {
    await DemoApiSession.restoreSession();
    if (!mounted) return;
    final hasSession = DemoApiSession.bearerToken.isNotEmpty;
    setState(() {
      _ready = hasSession;
      _baseUrlController.text = DemoApiSession.baseUrl;
    });
    if (hasSession) {
      await _ask(
        'وضعیت فعلی نگهداری این کارخانه را ارزیابی کن. '
        'خلاصه مدیریتی بده، سه اولویت اصلی و دلیل هرکدام را مشخص کن '
        'و بگو برای تصمیم دقیق‌تر چه داده‌ای کم است.',
        showUserMessage: false,
      );
    }
  }

  Future<void> _connect() async {
    final url = _baseUrlController.text.trim();
    final token = _tokenController.text.trim();
    if (url.isEmpty || token.isEmpty) {
      _showMessage('آدرس API و توکن معتبر را وارد کنید.');
      return;
    }

    setState(() => _loading = true);
    try {
      await DemoApiSession.configure(url: url, token: token);
      if (!mounted) return;
      setState(() {
        _ready = true;
        _loading = false;
      });
      await _ask(
        'وضعیت فعلی نگهداری این کارخانه را ارزیابی کن و سه اقدام اولویت‌دار را پیشنهاد بده.',
        showUserMessage: false,
      );
    } catch (error) {
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final message = _messageController.text.trim();
    if (message.isEmpty || _loading) return;
    _messageController.clear();
    await _ask(message);
  }

  Future<void> _ask(
    String prompt, {
    bool showUserMessage = true,
  }) async {
    if (_loading) return;
    if (DemoApiSession.bearerToken.isEmpty) {
      setState(() => _ready = false);
      return;
    }

    setState(() {
      _loading = true;
      if (showUserMessage) {
        _messages.add(_AssistantMessage(
          text: prompt,
          fromUser: true,
        ));
      }
    });
    _scrollToBottom();

    try {
      final result =
          await DemoApiSession.client.askMaintenanceAssistant(prompt);
      if (!mounted) return;

      final answer = result['answer']?.toString().trim() ?? '';
      final source = result['source']?.toString() ?? 'unknown';
      final model = result['model']?.toString();
      setState(() {
        _source = source;
        _model = model;
        _messages.add(_AssistantMessage(
          text: answer.isEmpty
              ? 'برای این پرسش پاسخ قابل استفاده‌ای از سرویس دریافت نشد. '
                  'اتصال API و تنظیمات دستیار را بررسی کنید.'
              : answer,
          fromUser: false,
          source: source,
          model: model,
          isError: answer.isEmpty,
        ));
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _messages.add(_AssistantMessage(
          text: _friendlyError(error),
          fromUser: false,
          isError: true,
        ));
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  String _friendlyError(Object error) {
    final value = error.toString();
    if (value.contains('401') || value.contains('403')) {
      return 'دسترسی دستیار رد شد. نشست کاربر، عضویت فعال و مجوز مشاهده دستورکار را بررسی کنید.';
    }
    if (value.contains('SocketException') || value.contains('Connection refused')) {
      return 'ارتباط با API برقرار نشد. آدرس سرویس و روشن بودن سرور را بررسی کنید.';
    }
    return value;
  }

  void _showMessage(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(value)),
    );
  }

  String get _engineLabel {
    if (_source == 'model') {
      return _model == null || _model!.isEmpty
          ? 'مدل هوش مصنوعی متصل'
          : 'مدل هوش مصنوعی · ' + _model!;
    }
    if (_source == 'rules') return 'موتور قواعد مهندسی · بدون مدل زبانی';
    return 'در انتظار دریافت داده';
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF2F5F7),
          appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            title: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE7F3F1),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: Color(0xFF087A76),
                  ),
                ),
                const SizedBox(width: 11),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'همیار هوشمند نگهداری',
                      style: TextStyle(
                        color: Color(0xFF183746),
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      'Maintenance Intelligence',
                      style: TextStyle(
                        color: Color(0xFF8798A1),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'تحلیل مجدد وضعیت',
                onPressed: _loading
                    ? null
                    : () => _ask(
                          'وضعیت فعلی نگهداری را دوباره بررسی کن. '
                          'اولویت‌ها را بر اساس ریسک و شواهد موجود مرتب کن.',
                          showUserMessage: false,
                        ),
                icon: const Icon(Icons.refresh_rounded),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                _introPanel(),
                if (!_ready)
                  Expanded(child: _connectionPanel())
                else ...[
                  _quickPromptPanel(),
                  Expanded(child: _conversationPanel()),
                  _composer(),
                ],
              ],
            ),
          ),
        ),
      );

  Widget _introPanel() => Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF123846), Color(0xFF0B6970), Color(0xFF138B80)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'از داده به تصمیم',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 21,
                    ),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'اولویت‌بندی دستورکار، کنترل PM، شناسایی نشانه‌های ریسک و تهیه پیشنهاد اجرایی بر اساس سوابق همین کارخانه.',
                    style: TextStyle(
                      color: Color(0xFFD5E9E8),
                      height: 1.7,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.verified_user_outlined,
                        size: 14,
                        color: Color(0xFFB4EBDD),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _engineLabel,
                          style: const TextStyle(
                            color: Color(0xFFE2F5F0),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .13),
                borderRadius: BorderRadius.circular(19),
                border: Border.all(
                  color: Colors.white.withValues(alpha: .18),
                ),
              ),
              child: const Icon(
                Icons.psychology_alt_rounded,
                color: Colors.white,
                size: 34,
              ),
            ),
          ],
        ),
      );

  Widget _quickPromptPanel() => SizedBox(
        width: double.infinity,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
          child: Row(
            children: [
              for (final prompt in _quickPrompts)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ActionChip(
                    onPressed: _loading ? null : () => _ask(prompt),
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFFDCE6EA)),
                    avatar: const Icon(
                      Icons.bolt_rounded,
                      size: 16,
                      color: Color(0xFF0B7774),
                    ),
                    label: Text(
                      prompt,
                      style: const TextStyle(
                        color: Color(0xFF375560),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );

  Widget _conversationPanel() => ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        itemCount: _messages.length + (_loading ? 1 : 0),
        itemBuilder: (context, index) {
          if (_loading && index == _messages.length) {
            return const _ThinkingBubble();
          }
          return _MessageBubble(message: _messages[index]);
        },
      );

  Widget _composer() => Container(
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 14),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xFFE2E9ED))),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _messageController,
                minLines: 1,
                maxLines: 4,
                maxLength: 2000,
                enabled: !_loading,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: 'مثلاً: علت افزایش کارهای اصلاحی چیست؟',
                  counterText: '',
                  filled: true,
                  fillColor: const Color(0xFFF4F7F8),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 13,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(17),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 9),
            SizedBox(
              height: 50,
              width: 52,
              child: FilledButton(
                onPressed: _loading ? null : _send,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF087A76),
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Icon(Icons.send_rounded),
              ),
            ),
          ],
        ),
      );

  Widget _connectionPanel() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFE0E8EC)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.link_rounded,
                    size: 42,
                    color: Color(0xFF0B7774),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'اتصال به سرویس نگهداری',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 17,
                      color: Color(0xFF183746),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'برای تحلیل اطلاعات واقعی، نشانی API و توکن نشست معتبر لازم است. کلید مدل هوش مصنوعی فقط باید روی سرور تنظیم شود و نباید در این برنامه وارد شود.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF71868F),
                      height: 1.8,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 17),
                  TextField(
                    controller: _baseUrlController,
                    decoration: const InputDecoration(
                      labelText: 'نشانی API',
                      hintText: 'http://127.0.0.1:5080',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _tokenController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'توکن نشست',
                    ),
                  ),
                  const SizedBox(height: 15),
                  FilledButton.icon(
                    onPressed: _loading ? null : _connect,
                    icon: const Icon(Icons.cloud_sync_rounded),
                    label: Text(_loading ? 'در حال اتصال...' : 'اتصال و شروع تحلیل'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _AssistantMessage {
  const _AssistantMessage({
    required this.text,
    required this.fromUser,
    this.source,
    this.model,
    this.isError = false,
  });

  final String text;
  final bool fromUser;
  final String? source;
  final String? model;
  final bool isError;
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final _AssistantMessage message;

  @override
  Widget build(BuildContext context) {
    final user = message.fromUser;
    final accent = message.isError
        ? const Color(0xFFB64D4D)
        : const Color(0xFF087A76);
    return Align(
      alignment: user ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 850),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: user ? const Color(0xFFE7F1F4) : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: user
                  ? const Color(0xFFD4E3E8)
                  : const Color(0xFFE3EAED),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    user ? Icons.person_outline_rounded : Icons.auto_awesome_rounded,
                    size: 16,
                    color: accent,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    user ? 'درخواست شما' : _sourceLabel(message.source, message.model),
                    style: TextStyle(
                      color: accent,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              SelectableText(
                message.text,
                style: const TextStyle(
                  color: Color(0xFF294652),
                  height: 1.85,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _sourceLabel(String? source, String? model) {
    if (source == 'model') {
      return model == null || model.isEmpty
          ? 'پاسخ مدل هوش مصنوعی'
          : 'پاسخ مدل · ' + model;
    }
    if (source == 'rules') return 'تحلیل موتور قواعد مهندسی';
    return 'پاسخ دستیار';
  }
}

class _ThinkingBubble extends StatelessWidget {
  const _ThinkingBubble();

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE3EAED)),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 10),
              Text(
                'در حال تحلیل داده‌های نگهداری...',
                style: TextStyle(
                  color: Color(0xFF627A84),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      );
}
