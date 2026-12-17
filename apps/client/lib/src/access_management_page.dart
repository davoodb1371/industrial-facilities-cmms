import 'package:material_ui/material_ui.dart';
import 'api_client.dart';

class AccessManagementPage extends StatefulWidget {
  const AccessManagementPage({super.key});
  @override
  State<AccessManagementPage> createState() => _AccessManagementPageState();
}

class _AccessManagementPageState extends State<AccessManagementPage> {
  List<Map<String, dynamic>> _members = [];
  List<Map<String, dynamic>> _invitations = [];
  bool _loading = false;

  static const _roleChoices = <(String, String, String)>[
    ('TenantAdmin', 'مدیر سازمان', 'مدیریت کاربران، نقش‌ها و همه تنظیمات'),
    ('AssetManager', 'مدیر دارایی', 'مدیریت شناسنامه تجهیزات و دستورکارها'),
    ('MaintenancePlanner', 'برنامه‌ریز نگهداری', 'تعریف PM، صدور و ارجاع دستورکار'),
    ('Technician', 'تکنسین', 'مشاهده کارهای ارجاعی، اجرای کار و ثبت فرم'),
    ('AssetViewer', 'مشاهده‌گر', 'مشاهده اطلاعات و گزارش‌ها بدون ثبت تغییر'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restore());
  }

  Future<void> _restore() async {
    await DemoApiSession.restoreSession();
    if (!mounted || DemoApiSession.bearerToken.isEmpty) return;
    await _load();
  }

  Future<void> _load() async {
    if (!mounted || DemoApiSession.bearerToken.isEmpty) return;
    setState(() => _loading = true);
    try {
      final client = DemoApiSession.client;
      final members = await client.listTenantMembers();
      final invitations = await client.listTenantInvitations();
      if (mounted) {
        setState(() {
          _members = members;
          _invitations = invitations;
        });
      }
    } catch (error) {
      _message(error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editMember({Map<String, dynamic>? member}) async {
    final currentRoles = (member?['roleCodes'] as List? ?? const []).map((x) => x.toString()).toList();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _MemberRoleDialog(
        userId: member?['userId']?.toString(),
        displayName: member?['displayName']?.toString(),
        email: member?['email']?.toString(),
        roles: currentRoles,
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _loading = true);
    try {
      final roleCodes = (result['roleCodes'] as List).map((x) => x.toString()).toList();
      if (member == null) {
        await DemoApiSession.client.createTenantInvitation(
          displayName: result['displayName'] as String,
          email: result['email'] as String,
          roleCodes: roleCodes,
        );
        _message('دعوت‌نامه به ایمیل گیرنده ارسال شد؛ پذیرش آن ۴۸ ساعت اعتبار دارد.');
      } else {
        await DemoApiSession.client.saveTenantMember(
          result['userId'] as String,
          displayName: result['displayName'] as String,
          email: result['email'] as String?,
          roleCodes: roleCodes,
        );
        _message('عضویت و نقش‌های کاربر ذخیره شد.');
      }
      await _load();
    } catch (error) {
      _message(error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _revoke(Map<String, dynamic> member) async {
    final userId = member['userId'].toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('لغو دسترسی کاربر'),
        content: Text('دسترسی کاربر ${_shortId(userId)} لغو شود؟ سوابق و دستورکارهای قبلی حذف نخواهند شد.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('بازگشت')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('لغو دسترسی')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _loading = true);
    try {
      await DemoApiSession.client.revokeTenantMember(userId);
      await _load();
      _message('دسترسی کاربر لغو شد؛ سوابق قبلی حفظ شده‌اند.');
    } catch (error) {
      _message(error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _revokeInvitation(Map<String, dynamic> invitation) async {
    final invitationId = invitation['id'].toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('لغو دعوت‌نامه'),
        content: Text('پیوند دعوت برای ${invitation['email']} غیرفعال شود؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('بازگشت')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('لغو دعوت')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _loading = true);
    try {
      await DemoApiSession.client.revokeTenantInvitation(invitationId);
      await _load();
      _message('دعوت‌نامه لغو شد.');
    } catch (error) {
      _message(error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _shortId(String value) => value.length > 12
      ? value.substring(0, 8) + '…' + value.substring(value.length - 4)
      : value;

  String _roleLabel(String code) {
    for (final role in _roleChoices) {
      if (role.$1 == code) return role.$2;
    }
    return code;
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF3F6F8),
          appBar: AppBar(
            title: const Text('مدیریت کاربران و سطح دسترسی'),
            actions: [
              IconButton(tooltip: 'بازخوانی اعضا', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded)),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _loading ? null : () => _editMember(),
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: const Text('دعوت عضو سازمان'),
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              children: [
                if (_loading) const LinearProgressIndicator(),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(children: [
                          Icon(Icons.admin_panel_settings_outlined, color: Color(0xFF176B70)),
                          SizedBox(width: 8),
                          Text('کنترل دسترسی در محدوده سازمان', style: TextStyle(fontWeight: FontWeight.w900)),
                        ]),
                        const SizedBox(height: 8),
                        const Text(
                          'برای عضو جدید، ایمیل و نقش را ثبت کنید. پیوند یک‌بارمصرف به ایمیل ارسال می‌شود؛ حساب ورود و عضویت سازمانی پس از پذیرش دعوت ساخته می‌شود.',
                          style: TextStyle(fontSize: 11, height: 1.7, color: Color(0xFF617780)),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [for (final role in _roleChoices) Chip(label: Text(role.$2, style: const TextStyle(fontSize: 9)), visualDensity: VisualDensity.compact)],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: Text('دعوت‌های در انتظار پذیرش (${_invitations.length})', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF214653)))),
                  ],
                ),
                const SizedBox(height: 8),
                if (_invitations.isEmpty)
                  const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('دعوت فعالی وجود ندارد.', textAlign: TextAlign.center))),
                ..._invitations.map((invitation) => Card(
                  child: ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.mark_email_unread_outlined)),
                    title: Text(invitation['email']?.toString() ?? ''),
                    subtitle: Text('${invitation['displayName'] ?? ''} • انقضا: ${invitation['expiresAtUtc'] ?? ''}', style: const TextStyle(fontSize: 10)),
                    trailing: IconButton(
                      tooltip: 'لغو دعوت‌نامه',
                      onPressed: _loading ? null : () => _revokeInvitation(invitation),
                      icon: const Icon(Icons.cancel_outlined, color: Color(0xFFB05B52)),
                    ),
                  ),
                )),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: Text('اعضای ثبت‌شده (${_members.length})', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF214653)))),
                    Text(_members.where((x) => x['isActive'] == true).length.toString() + ' فعال', style: const TextStyle(fontSize: 11, color: Color(0xFF16836D))),
                  ],
                ),
                const SizedBox(height: 8),
                if (_members.isEmpty && !_loading)
                  const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('عضوی برای نمایش ثبت نشده است.', textAlign: TextAlign.center))),
                ..._members.map((member) {
                  final userId = member['userId'].toString();
                  final active = member['isActive'] == true;
                  final roles = (member['roleCodes'] as List? ?? const []).map((x) => x.toString()).toList();
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(13),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: active ? const Color(0xFFE2F1EE) : const Color(0xFFE9ECEF),
                                child: Icon(Icons.person_outline_rounded, color: active ? const Color(0xFF176F70) : Colors.grey),
                              ),
                              const SizedBox(width: 10),
                              Expanded(child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (member['displayName'] ?? '').toString().trim().isEmpty
                                        ? 'کاربر ' + _shortId(userId)
                                        : member['displayName'].toString(),
                                    style: const TextStyle(fontWeight: FontWeight.w900),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    [
                                      userId,
                                      if ((member['email'] ?? '').toString().trim().isNotEmpty)
                                        member['email'].toString().trim(),
                                    ].join(' • '),
                                    style: const TextStyle(fontSize: 9, color: Color(0xFF82949B)),
                                  ),
                                ],
                              )),
                              Chip(
                                label: Text(active ? 'فعال' : 'لغوشده', style: const TextStyle(fontSize: 9)),
                                backgroundColor: active ? const Color(0xFFE5F4EF) : const Color(0xFFF1EEEE),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: roles.isEmpty
                                ? [const Chip(label: Text('بدون نقش', style: TextStyle(fontSize: 9)))]
                                : roles.map((role) => Chip(label: Text(_roleLabel(role), style: const TextStyle(fontSize: 9)), visualDensity: VisualDensity.compact)).toList(),
                          ),
                          const Divider(height: 18),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _loading ? null : () => _editMember(member: member),
                                  icon: const Icon(Icons.manage_accounts_outlined, size: 17),
                                  label: Text(active ? 'ویرایش نقش‌ها' : 'فعال‌سازی مجدد'),
                                ),
                              ),
                              if (active) ...[
                                const SizedBox(width: 8),
                                IconButton(tooltip: 'لغو دسترسی', onPressed: _loading ? null : () => _revoke(member), icon: const Icon(Icons.person_off_outlined, color: Color(0xFFB05B52))),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      );
}

class _MemberRoleDialog extends StatefulWidget {
  const _MemberRoleDialog({
    this.userId,
    this.displayName,
    this.email,
    required this.roles,
  });
  final String? userId;
  final String? displayName;
  final String? email;
  final List<String> roles;
  @override
  State<_MemberRoleDialog> createState() => _MemberRoleDialogState();
}

class _MemberRoleDialogState extends State<_MemberRoleDialog> {
  bool _validEmail(String value) =>
      const RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value);

  late final TextEditingController _userId;
  late final TextEditingController _displayName;
  late final TextEditingController _email;
  late final Set<String> _roles;
  static const _rolesCatalog = <(String, String, String)>[
    ('TenantAdmin', 'مدیر سازمان', 'مدیریت اعضا و همه دسترسی‌ها'),
    ('AssetManager', 'مدیر دارایی', 'مدیریت تجهیزات و دستورکارها'),
    ('MaintenancePlanner', 'برنامه‌ریز نگهداری', 'مدیریت برنامه‌ها و ارجاع کار'),
    ('Technician', 'تکنسین', 'کارهای ارجاعی، فرم اجرا و تکمیل کار'),
    ('AssetViewer', 'مشاهده‌گر', 'فقط مشاهده اطلاعات'),
  ];

  @override
  void initState() {
    super.initState();
    _userId = TextEditingController(text: widget.userId ?? '');
    _displayName = TextEditingController(text: widget.displayName ?? '');
    _email = TextEditingController(text: widget.email ?? '');
    _roles = Set<String>.from(
      widget.roles.isEmpty && widget.userId == null
          ? const ['Technician']
          : widget.roles,
    );
  }

  @override
  void dispose() {
    _userId.dispose();
    _displayName.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(widget.userId == null ? 'دعوت عضو سازمان' : 'ویرایش نقش‌های عضو'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.userId != null) ...[
                    TextField(
                      controller: _userId,
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: 'شناسه کاربر',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ] else ...[
                    const Text(
                      'پس از ارسال، پیوند پذیرش فقط به ایمیل گیرنده فرستاده می‌شود. دعوت تا ۴۸ ساعت و فقط یک‌بار معتبر است.',
                      style: TextStyle(fontSize: 11, height: 1.6),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _displayName,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'نام و نام خانوادگی',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _email,
                    onChanged: (_) => setState(() {}),
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: widget.userId == null ? 'ایمیل سازمانی (اجباری)' : 'ایمیل سازمانی',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text('نقش‌های این عضو', style: TextStyle(fontWeight: FontWeight.w900)),
                  for (final role in _rolesCatalog)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _roles.contains(role.$1),
                      title: Text(role.$2),
                      subtitle: Text(role.$3),
                      onChanged: (value) => setState(() {
                        if (value == true) {
                          _roles.add(role.$1);
                        } else {
                          _roles.remove(role.$1);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
            FilledButton.icon(
              onPressed: _displayName.text.trim().isEmpty ||
                      _roles.isEmpty ||
                      (widget.userId == null && !_validEmail(_email.text.trim()))
                  ? null
                  : () {
                      final id = _userId.text.trim();
                      final name = _displayName.text.trim();
                      final email = _email.text.trim();
                      if (name.isEmpty || (widget.userId != null && id.isEmpty)) return;
                      Navigator.pop(context, {
                        if (widget.userId != null) 'userId': id,
                        'displayName': name,
                        'email': email.isEmpty ? null : email,
                        'roleCodes': _roles.toList(),
                      });
                    },
              icon: Icon(widget.userId == null ? Icons.send_outlined : Icons.save_outlined),
              label: Text(widget.userId == null ? 'ارسال دعوت' : 'ذخیره دسترسی‌ها'),
            ),
          ],
        ),
      );
}
).hasMatch(value);

  late final TextEditingController _userId;
  late final TextEditingController _displayName;
  late final TextEditingController _email;
  late final Set<String> _roles;
  static const _rolesCatalog = <(String, String, String)>[
    ('TenantAdmin', 'مدیر سازمان', 'مدیریت اعضا و همه دسترسی‌ها'),
    ('AssetManager', 'مدیر دارایی', 'مدیریت تجهیزات و دستورکارها'),
    ('MaintenancePlanner', 'برنامه‌ریز نگهداری', 'مدیریت برنامه‌ها و ارجاع کار'),
    ('Technician', 'تکنسین', 'کارهای ارجاعی، فرم اجرا و تکمیل کار'),
    ('AssetViewer', 'مشاهده‌گر', 'فقط مشاهده اطلاعات'),
  ];

  @override
  void initState() {
    super.initState();
    _userId = TextEditingController(text: widget.userId ?? '');
    _displayName = TextEditingController(text: widget.displayName ?? '');
    _email = TextEditingController(text: widget.email ?? '');
    _roles = Set<String>.from(
      widget.roles.isEmpty && widget.userId == null
          ? const ['Technician']
          : widget.roles,
    );
  }

  @override
  void dispose() {
    _userId.dispose();
    _displayName.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(widget.userId == null ? 'دعوت عضو سازمان' : 'ویرایش نقش‌های عضو'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.userId != null) ...[
                    TextField(
                      controller: _userId,
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: 'شناسه کاربر',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ] else ...[
                    const Text(
                      'پس از ارسال، پیوند پذیرش فقط به ایمیل گیرنده فرستاده می‌شود. دعوت تا ۴۸ ساعت و فقط یک‌بار معتبر است.',
                      style: TextStyle(fontSize: 11, height: 1.6),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _displayName,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'نام و نام خانوادگی',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _email,
                    onChanged: (_) => setState(() {}),
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: widget.userId == null ? 'ایمیل سازمانی (اجباری)' : 'ایمیل سازمانی',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text('نقش‌های این عضو', style: TextStyle(fontWeight: FontWeight.w900)),
                  for (final role in _rolesCatalog)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _roles.contains(role.$1),
                      title: Text(role.$2),
                      subtitle: Text(role.$3),
                      onChanged: (value) => setState(() {
                        if (value == true) {
                          _roles.add(role.$1);
                        } else {
                          _roles.remove(role.$1);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
            FilledButton.icon(
              onPressed: _displayName.text.trim().isEmpty ||
                      _roles.isEmpty ||
                      (widget.userId == null && !_validEmail(_email.text.trim()))
                  ? null
                  : () {
                      final id = _userId.text.trim();
                      final name = _displayName.text.trim();
                      final email = _email.text.trim();
                      if (name.isEmpty || (widget.userId != null && id.isEmpty)) return;
                      Navigator.pop(context, {
                        if (widget.userId != null) 'userId': id,
                        'displayName': name,
                        'email': email.isEmpty ? null : email,
                        'roleCodes': _roles.toList(),
                      });
                    },
              icon: Icon(widget.userId == null ? Icons.send_outlined : Icons.save_outlined),
              label: Text(widget.userId == null ? 'ارسال دعوت' : 'ذخیره دسترسی‌ها'),
            ),
          ],
        ),
      );
}
).hasMatch(value);

  late final TextEditingController _userId;
  late final TextEditingController _displayName;
  late final TextEditingController _email;
  late final Set<String> _roles;
  static const _rolesCatalog = <(String, String, String)>[
    ('TenantAdmin', 'مدیر سازمان', 'مدیریت اعضا و همه دسترسی‌ها'),
    ('AssetManager', 'مدیر دارایی', 'مدیریت تجهیزات و دستورکارها'),
    ('MaintenancePlanner', 'برنامه‌ریز نگهداری', 'مدیریت برنامه‌ها و ارجاع کار'),
    ('Technician', 'تکنسین', 'کارهای ارجاعی، فرم اجرا و تکمیل کار'),
    ('AssetViewer', 'مشاهده‌گر', 'فقط مشاهده اطلاعات'),
  ];

  @override
  void initState() {
    super.initState();
    _userId = TextEditingController(text: widget.userId ?? '');
    _displayName = TextEditingController(text: widget.displayName ?? '');
    _email = TextEditingController(text: widget.email ?? '');
    _roles = Set<String>.from(
      widget.roles.isEmpty && widget.userId == null
          ? const ['Technician']
          : widget.roles,
    );
  }

  @override
  void dispose() {
    _userId.dispose();
    _displayName.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(widget.userId == null ? 'دعوت عضو سازمان' : 'ویرایش نقش‌های عضو'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.userId != null) ...[
                    TextField(
                      controller: _userId,
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: 'شناسه کاربر',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ] else ...[
                    const Text(
                      'پس از ارسال، پیوند پذیرش فقط به ایمیل گیرنده فرستاده می‌شود. دعوت تا ۴۸ ساعت و فقط یک‌بار معتبر است.',
                      style: TextStyle(fontSize: 11, height: 1.6),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _displayName,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'نام و نام خانوادگی',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _email,
                    onChanged: (_) => setState(() {}),
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: widget.userId == null ? 'ایمیل سازمانی (اجباری)' : 'ایمیل سازمانی',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text('نقش‌های این عضو', style: TextStyle(fontWeight: FontWeight.w900)),
                  for (final role in _rolesCatalog)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _roles.contains(role.$1),
                      title: Text(role.$2),
                      subtitle: Text(role.$3),
                      onChanged: (value) => setState(() {
                        if (value == true) {
                          _roles.add(role.$1);
                        } else {
                          _roles.remove(role.$1);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
            FilledButton.icon(
              onPressed: _displayName.text.trim().isEmpty ||
                      _roles.isEmpty ||
                      (widget.userId == null && !_validEmail(_email.text.trim()))
                  ? null
                  : () {
                      final id = _userId.text.trim();
                      final name = _displayName.text.trim();
                      final email = _email.text.trim();
                      if (name.isEmpty || (widget.userId != null && id.isEmpty)) return;
                      Navigator.pop(context, {
                        if (widget.userId != null) 'userId': id,
                        'displayName': name,
                        'email': email.isEmpty ? null : email,
                        'roleCodes': _roles.toList(),
                      });
                    },
              icon: Icon(widget.userId == null ? Icons.send_outlined : Icons.save_outlined),
              label: Text(widget.userId == null ? 'ارسال دعوت' : 'ذخیره دسترسی‌ها'),
            ),
          ],
        ),
      );
}
).hasMatch(value);

  late final TextEditingController _userId;
  late final TextEditingController _displayName;
  late final TextEditingController _email;
  late final Set<String> _roles;
  static const _rolesCatalog = <(String, String, String)>[
    ('TenantAdmin', 'مدیر سازمان', 'مدیریت اعضا و همه دسترسی‌ها'),
    ('AssetManager', 'مدیر دارایی', 'مدیریت تجهیزات و دستورکارها'),
    ('MaintenancePlanner', 'برنامه‌ریز نگهداری', 'مدیریت برنامه‌ها و ارجاع کار'),
    ('Technician', 'تکنسین', 'کارهای ارجاعی، فرم اجرا و تکمیل کار'),
    ('AssetViewer', 'مشاهده‌گر', 'فقط مشاهده اطلاعات'),
  ];

  @override
  void initState() {
    super.initState();
    _userId = TextEditingController(text: widget.userId ?? '');
    _displayName = TextEditingController(text: widget.displayName ?? '');
    _email = TextEditingController(text: widget.email ?? '');
    _roles = Set<String>.from(
      widget.roles.isEmpty && widget.userId == null
          ? const ['Technician']
          : widget.roles,
    );
  }

  @override
  void dispose() {
    _userId.dispose();
    _displayName.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(widget.userId == null ? 'دعوت عضو سازمان' : 'ویرایش نقش‌های عضو'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.userId != null) ...[
                    TextField(
                      controller: _userId,
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: 'شناسه کاربر',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ] else ...[
                    const Text(
                      'پس از ارسال، پیوند پذیرش فقط به ایمیل گیرنده فرستاده می‌شود. دعوت تا ۴۸ ساعت و فقط یک‌بار معتبر است.',
                      style: TextStyle(fontSize: 11, height: 1.6),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _displayName,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'نام و نام خانوادگی',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _email,
                    onChanged: (_) => setState(() {}),
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: widget.userId == null ? 'ایمیل سازمانی (اجباری)' : 'ایمیل سازمانی',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text('نقش‌های این عضو', style: TextStyle(fontWeight: FontWeight.w900)),
                  for (final role in _rolesCatalog)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _roles.contains(role.$1),
                      title: Text(role.$2),
                      subtitle: Text(role.$3),
                      onChanged: (value) => setState(() {
                        if (value == true) {
                          _roles.add(role.$1);
                        } else {
                          _roles.remove(role.$1);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
            FilledButton.icon(
              onPressed: _displayName.text.trim().isEmpty ||
                      _roles.isEmpty ||
                      (widget.userId == null && !_validEmail(_email.text.trim()))
                  ? null
                  : () {
                      final id = _userId.text.trim();
                      final name = _displayName.text.trim();
                      final email = _email.text.trim();
                      if (name.isEmpty || (widget.userId != null && id.isEmpty)) return;
                      Navigator.pop(context, {
                        if (widget.userId != null) 'userId': id,
                        'displayName': name,
                        'email': email.isEmpty ? null : email,
                        'roleCodes': _roles.toList(),
                      });
                    },
              icon: Icon(widget.userId == null ? Icons.send_outlined : Icons.save_outlined),
              label: Text(widget.userId == null ? 'ارسال دعوت' : 'ذخیره دسترسی‌ها'),
            ),
          ],
        ),
      );
}
