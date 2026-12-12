import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api/api_client.dart';

class EcosystemSettingsSection extends StatefulWidget {
  const EcosystemSettingsSection({
    super.key,
    required this.companyId,
    required this.accessToken,
    required this.api,
  });

  final String companyId;
  final String accessToken;
  final ApiClient api;

  @override
  State<EcosystemSettingsSection> createState() =>
      _EcosystemSettingsSectionState();
}

class _EcosystemSettingsSectionState extends State<EcosystemSettingsSection> {
  bool _loading = true;
  bool _busy = false;
  bool _mobileCompanionEnabled = true;
  List<Map<String, dynamic>> _connections = const [];
  List<Map<String, dynamic>> _warehouses = const [];

  bool get _apiIsLocal {
    final value = ApiClient.configuredBaseUrl.toLowerCase();
    return value.contains('127.0.0.1') ||
        value.contains('localhost') ||
        value.contains('10.0.2.2');
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.api.getEcosystemSettings(bearerToken: widget.accessToken),
        widget.api.getEcosystemConnections(bearerToken: widget.accessToken),
        widget.api.getWarehouses(bearerToken: widget.accessToken),
      ]);
      if (!mounted) return;
      final settings = Map<String, dynamic>.from(results[0] as Map);
      setState(() {
        _mobileCompanionEnabled =
            settings['mobileCompanionEnabled'] as bool? ?? true;
        _connections = (results[1] as List<Map<String, dynamic>>);
        _warehouses = (results[2] as List<Map<String, dynamic>>)
            .where((warehouse) => warehouse['isActive'] != false)
            .toList(growable: false);
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message(error.message, error: true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('بارگذاری تنظیمات اکوسیستم انجام نشد: $error', error: true);
    }
  }

  Future<void> _setMobileCompanion(bool enabled) async {
    if (!enabled) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('غیرفعال‌سازی حالت همراه'),
          content: const Text(
            'با این کار ورود نسخه‌های همراه Android و iOS مسدود می‌شود و نشست دستگاه‌های همراه فعلی نیز باطل خواهد شد. نسخه دسکتاپ و اتصال زروان و مال تحت تأثیر قرار نمی‌گیرند. ادامه می‌دهید؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFC7473A),
              ),
              child: const Text('غیرفعال‌سازی'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    setState(() => _busy = true);
    try {
      final result = await widget.api.updateEcosystemSettings(
        bearerToken: widget.accessToken,
        mobileCompanionEnabled: enabled,
      );
      if (!mounted) return;
      setState(() {
        _mobileCompanionEnabled =
            result['mobileCompanionEnabled'] as bool? ?? enabled;
      });
      _message(
        enabled
            ? 'حالت همراه فعال شد.'
            : 'حالت همراه غیرفعال شد و نشست دستگاه‌های همراه باطل شدند.',
      );
    } on ApiException catch (error) {
      _message(error.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connect(String productKey) async {
    final name = TextEditingController(
      text: productKey == 'zervan' ? 'زروان' : 'مال',
    );
    final isMaal = productKey == 'maal';
    final selectedScopes = <String>{
      if (isMaal) ...['catalog.read', 'inventory.read', 'warehouse.read']
      else ...['calendar.events.read', 'calendar.reminders.read'],
    };
    String? selectedWarehouse = isMaal && _warehouses.isNotEmpty
        ? _warehouses.first['id']?.toString()
        : null;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(isMaal ? 'اتصال افزونه مال' : 'اتصال زروان'),
          content: SizedBox(
            width: 540,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(
                      labelText: 'نام این اتصال',
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'دسترسی‌های مجاز',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  if (isMaal) ...[
                    _scopeTile(
                      context,
                      setDialogState,
                      selectedScopes,
                      'catalog.read',
                      'کاتالوگ کالا',
                      'شناسه، نام، بارکد، واحد و قیمت فروش کالاها.',
                    ),
                    _scopeTile(
                      context,
                      setDialogState,
                      selectedScopes,
                      'inventory.read',
                      'موجودی انبار',
                      'مقدار موجودی فقط از انبار انتخاب‌شده.',
                    ),
                    _scopeTile(
                      context,
                      setDialogState,
                      selectedScopes,
                      'warehouse.read',
                      'مشخصات انبار',
                      'نام و شناسه انبار متصل.',
                    ),
                    _scopeTile(
                      context,
                      setDialogState,
                      selectedScopes,
                      'sales.write',
                      'ثبت فروش در زر',
                      'ثبت فاکتور، خروج موجودی و سند حسابداری در انبار انتخاب‌شده؛ این مجوز به‌صورت پیش‌فرض خاموش است.',
                    ),
                    _scopeTile(
                      context,
                      setDialogState,
                      selectedScopes,
                      'catalog.cost.read',
                      'بهای خرید کالا',
                      'اطلاعات بهای خرید؛ به‌صورت پیش‌فرض خاموش است.',
                    ),
                    _scopeTile(
                      context,
                      setDialogState,
                      selectedScopes,
                      'inventory.cost.read',
                      'ارزش و میانگین بهای موجودی',
                      'اطلاعات بهای تمام‌شده انبار؛ به‌صورت پیش‌فرض خاموش است.',
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: selectedWarehouse,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'انبار مرتبط با فروشگاه مال',
                      ),
                      items: [
                        for (final warehouse in _warehouses)
                          DropdownMenuItem(
                            value: warehouse['id'].toString(),
                            child: Text(
                              '${warehouse['code']} — ${warehouse['name']}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) {
                        setDialogState(() => selectedWarehouse = value);
                      },
                    ),
                    if (_warehouses.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'برای اتصال موجودی، ابتدا در زر یک انبار فعال ایجاد کنید.',
                          style: TextStyle(color: Color(0xFFC7473A), fontSize: 12),
                        ),
                      ),
                  ] else ...[
                    _scopeTile(
                      context,
                      setDialogState,
                      selectedScopes,
                      'calendar.events.read',
                      'رویدادها و موعدها',
                      'عنوان، تاریخ، ساعت و وضعیت رویدادهای مجاز.',
                    ),
                    _scopeTile(
                      context,
                      setDialogState,
                      selectedScopes,
                      'calendar.reminders.read',
                      'زمان یادآوری',
                      'زمان‌بندی یادآوری برای اعلان مستقل در زروان.',
                    ),
                    _scopeTile(
                      context,
                      setDialogState,
                      selectedScopes,
                      'calendar.event-details.read',
                      'توضیحات رویدادها',
                      'متن توضیحات؛ به‌صورت پیش‌فرض خاموش است.',
                    ),
                    _scopeTile(
                      context,
                      setDialogState,
                      selectedScopes,
                      'calendar.finance.summary.read',
                      'خلاصه مالی',
                      'جمع‌بندی ورودی و خروجی مالی به تفکیک ارز.',
                    ),
                    _scopeTile(
                      context,
                      setDialogState,
                      selectedScopes,
                      'calendar.finance.details.read',
                      'مبلغ جزئی رویدادهای مالی',
                      'مبلغ و ارز هر رویداد؛ به‌صورت پیش‌فرض خاموش است.',
                    ),
                  ],
                  const SizedBox(height: 10),
                  const Text(
                    'هر دسترسی را می‌توان بعداً با لغو اتصال باطل کرد. کلید اتصال فقط یک‌بار نمایش داده می‌شود.',
                    style: TextStyle(
                      color: Color(0xFF7B8490),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: selectedScopes.isEmpty ||
                      name.text.trim().length < 2 ||
                      (isMaal &&
                          (!selectedScopes.contains('catalog.read') ||
                               (selectedScopes.contains('sales.write') &&
                                   (!selectedScopes.contains('inventory.read') ||
                                       !selectedScopes.contains('warehouse.read') ||
                                       selectedWarehouse == null)) ||
                              (selectedScopes.contains('catalog.cost.read') &&
                                  !selectedScopes.contains('catalog.read')) ||
                              (selectedScopes.contains('inventory.cost.read') &&
                                  !selectedScopes.contains('inventory.read')) ||
                              (selectedScopes.contains('inventory.read') &&
                                  (selectedWarehouse == null ||
                                      !selectedScopes.contains('warehouse.read')))))
                  ? null
                  : () => Navigator.pop(dialogContext, true),
              child: const Text('ایجاد اتصال امن'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) {
      name.dispose();
      return;
    }

    setState(() => _busy = true);
    try {
      final result = await widget.api.createEcosystemConnection(
        bearerToken: widget.accessToken,
        productKey: productKey,
        displayName: name.text.trim(),
        scopes: selectedScopes.toList(growable: false),
        warehouseId: isMaal && selectedScopes.contains('inventory.read')
            ? selectedWarehouse
            : null,
      );
      name.dispose();
      if (!mounted) return;
      await _showConnectionSecret(result);
      await _load();
    } on ApiException catch (error) {
      name.dispose();
      _message(error.message, error: true);
    } catch (error) {
      name.dispose();
      _message('ایجاد اتصال انجام نشد: $error', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _scopeTile(
    BuildContext context,
    StateSetter setDialogState,
    Set<String> selected,
    String scope,
    String title,
    String description,
  ) {
    return CheckboxListTile(
      value: selected.contains(scope),
      onChanged: (checked) {
        setDialogState(() {
          if (checked == true) {
            selected.add(scope);
          } else {
            selected.remove(scope);
          }
        });
      },
      title: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
      subtitle: Text(description, style: const TextStyle(fontSize: 10)),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      dense: true,
    );
  }

  Future<void> _showConnectionSecret(Map<String, dynamic> result) async {
    final token = result['accessToken']?.toString() ?? '';
    final connection = Map<String, dynamic>.from(
      result['connection'] as Map? ?? const {},
    );
    final product = connection['productKey'] == 'maal' ? 'مال' : 'زروان';
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.verified_rounded, color: Color(0xFF278B62)),
            SizedBox(width: 8),
            Expanded(child: Text('اتصال ایجاد شد')),
          ],
        ),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'کلید اتصال $product فقط همین یک‌بار نمایش داده می‌شود. آن را در تنظیمات برنامه مقصد وارد کنید و در اختیار شخص دیگری قرار ندهید.',
                ),
                const SizedBox(height: 14),
                const Text('نشانی API زر', style: TextStyle(fontWeight: FontWeight.w800)),
                SelectableText(
                  ApiClient.configuredBaseUrl,
                  textDirection: TextDirection.ltr,
                ),
                TextButton.icon(
                  onPressed: () => Clipboard.setData(
                    ClipboardData(text: ApiClient.configuredBaseUrl),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('کپی نشانی API'),
                ),
                const SizedBox(height: 8),
                const Text('کلید محرمانه اتصال', style: TextStyle(fontWeight: FontWeight.w800)),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F5F7),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SelectableText(
                    token,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => Clipboard.setData(ClipboardData(text: token)),
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('کپی کلید اتصال'),
                ),
                if (_apiIsLocal)
                  const Text(
                    'هشدار: API فعلی روی localhost است و از گوشی یا رایانه دیگر قابل دسترسی نیست. برای اتصال مستقل، API زر باید روی سرور یا نشانی شبکه قابل دسترس اجرا شود.',
                    style: TextStyle(
                      color: Color(0xFF9A6B00),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('کلید را ذخیره کردم'),
          ),
        ],
      ),
    );
  }

  Future<void> _revoke(Map<String, dynamic> connection) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('لغو اتصال'),
        content: Text(
          'دسترسی «${connection['displayName']}» فوراً باطل می‌شود. برنامه مقصد دیگر نمی‌تواند اطلاعات زر را دریافت کند. ادامه می‌دهید؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFC7473A),
            ),
            child: const Text('لغو اتصال'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      await widget.api.revokeEcosystemConnection(
        bearerToken: widget.accessToken,
        connectionId: connection['id'].toString(),
      );
      _message('دسترسی اتصال باطل شد.');
      await _load();
    } on ApiException catch (error) {
      _message(error.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value),
        backgroundColor: error ? const Color(0xFFC7473A) : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          _sectionCard(
            icon: Icons.phonelink_setup_rounded,
            title: 'حالت همراه زر',
            subtitle: 'اتصال امن نسخه Android و iOS به شرکت و همگام‌سازی دستگاه‌ها.',
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _mobileCompanionEnabled,
              onChanged: _busy ? null : _setMobileCompanion,
              title: const Text(
                'فعال‌سازی حالت همراه',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                _mobileCompanionEnabled
                    ? 'ورود و همگام‌سازی دستگاه‌های همراه مجاز است.'
                    : 'ورود دستگاه‌های همراه مسدود است.',
              ),
            ),
          ),
          const SizedBox(height: 12),
          _sectionCard(
            icon: Icons.hub_outlined,
            title: 'اتصال نرم‌افزارهای اکوسیستم',
            subtitle: 'هر برنامه فقط به داده‌هایی دسترسی دارد که در این بخش مجاز کرده‌اید.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _connect('zervan'),
                      icon: const Icon(Icons.calendar_month_rounded),
                      label: const Text('اتصال زروان'),
                    ),
                    FilledButton.icon(
                      onPressed: _busy ? null : () => _connect('maal'),
                      icon: const Icon(Icons.storefront_outlined),
                      label: const Text('اتصال مال'),
                    ),
                  ],
                ),
                if (_apiIsLocal) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'API فعلی زر روی همین دستگاه تنظیم شده است. برای دریافت مستقل اطلاعات در زروان یا مال، سرور API باید در شبکه یا اینترنت در دسترس باشد.',
                    style: TextStyle(
                      color: Color(0xFF9A6B00),
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          _sectionCard(
            icon: Icons.devices_other_rounded,
            title: 'اتصال‌های فعال',
            subtitle: 'کلیدها به‌صورت هش‌شده نگهداری می‌شوند و امکان لغو فوری دسترسی وجود دارد.',
            child: _connections.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      'هنوز هیچ نرم‌افزاری به زر متصل نشده است.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF858B95)),
                    ),
                  )
                : Column(
                    children: [
                      for (final connection in _connections) ...[
                        _connectionTile(connection),
                        const Divider(height: 18),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          _sectionCard(
            icon: Icons.verified_user_outlined,
            title: 'حریم خصوصی و امنیت',
            subtitle: 'قواعد اتصال',
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PolicyLine('هر اتصال، کلید مستقل و مجوزهای محدود خودش را دارد.'),
                _PolicyLine('اطلاعات مالی جزئی و بهای خرید به‌صورت پیش‌فرض ارسال نمی‌شوند.'),
                _PolicyLine('اتصال مال به یک انبار مشخص محدود می‌شود.'),
                _PolicyLine('لغو اتصال، کلید همان برنامه را فوراً بی‌اعتبار می‌کند.'),
                _PolicyLine('هیچ برنامه‌ای به پایگاه داده داخلی زر دسترسی مستقیم ندارد.'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _connectionTile(Map<String, dynamic> connection) {
    final productKey = connection['productKey']?.toString() ?? '';
    final isMaal = productKey == 'maal';
    final status = connection['status']?.toString() ?? 'Unknown';
    final scopes = (connection['scopes'] as List<dynamic>? ?? const [])
        .map((scope) => scope.toString())
        .toList(growable: false);
    final connected = status == 'Connected';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          backgroundColor: isMaal
              ? const Color(0xFFFFF3D4)
              : const Color(0xFFE7F4F1),
          child: Icon(
            isMaal ? Icons.storefront_outlined : Icons.calendar_month_rounded,
            color: isMaal
                ? const Color(0xFFB78316)
                : const Color(0xFF16877D),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                connection['displayName']?.toString() ?? 'اتصال',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              Text(
                isMaal ? 'افزونه فروشگاهی مال' : 'تقویم و یادآوری زروان',
                style: const TextStyle(color: Color(0xFF858B95), fontSize: 11),
              ),
              if (connection['warehouseName'] != null)
                Text(
                  'انبار: ${connection['warehouseName']}',
                  style: const TextStyle(color: Color(0xFF858B95), fontSize: 10),
                ),
              const SizedBox(height: 5),
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  for (final scope in scopes)
                    Chip(
                      label: Text(scope, style: const TextStyle(fontSize: 9)),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                    ),
                ],
              ),
              Text(
                'آخرین ارتباط: ${connection['lastUsedAt'] ?? 'هنوز استفاده نشده'}',
                style: const TextStyle(color: Color(0xFF858B95), fontSize: 10),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Column(
          children: [
            Chip(
              label: Text(_statusLabel(status)),
              backgroundColor: connected
                  ? const Color(0xFFE4F4EC)
                  : const Color(0xFFF1F2F4),
              labelStyle: TextStyle(
                color: connected
                    ? const Color(0xFF278B62)
                    : const Color(0xFF858B95),
                fontSize: 10,
              ),
            ),
            if (connected)
              TextButton(
                onPressed: _busy ? null : () => _revoke(connection),
                child: const Text(
                  'لغو دسترسی',
                  style: TextStyle(color: Color(0xFFC7473A), fontSize: 11),
                ),
              ),
          ],
        ),
      ],
    );
  }

  String _statusLabel(String status) => switch (status) {
        'Connected' => 'متصل',
        'Expired' => 'منقضی',
        'Revoked' => 'لغوشده',
        _ => 'نامشخص',
      };

  Widget _sectionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE7EAEE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: const Color(0xFF16877D)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xFF303640),
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(color: Color(0xFF858B95), fontSize: 11),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _PolicyLine extends StatelessWidget {
  const _PolicyLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle_outline, size: 16, color: Color(0xFF278B62)),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Color(0xFF626A75), fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}
