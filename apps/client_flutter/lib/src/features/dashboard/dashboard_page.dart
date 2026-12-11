import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/database/local_database.dart';
import '../../core/date/jalali_date.dart';
import '../accounting/accounting_home_page.dart';
import '../calendar/calendar_page.dart';
import '../auth/login_page.dart';
import '../reports/reports_center_page.dart';
import '../sales_inventory/sales_inventory_home_page.dart';
import '../settings/settings_page.dart';
import '../treasury/treasury_home_page.dart';

enum _Destination { accounting, sales, treasury, reports, settings, calendar }

class DashboardPage extends StatelessWidget {
  const DashboardPage({
    super.key,
    required this.displayName,
    required this.role,
    required this.companyId,
    required this.accessToken,
    required this.localDatabase,
    required this.accountsSynced,
    this.isDemoMode = false,
  });

  final String displayName;
  final String role;
  final String companyId;
  final String accessToken;
  final LocalDatabase localDatabase;
  final bool accountsSynced;
  final bool isDemoMode;

  static const _operations = <_ActionSpec>[
    _ActionSpec('تقویم هوشمند', Icons.calendar_month_rounded, Color(0xFF16877D), _Destination.calendar),
    _ActionSpec('فاکتور فروش', Icons.point_of_sale_rounded, Color(0xFFD88B00), _Destination.sales),
    _ActionSpec('رسید خرید', Icons.shopping_basket_outlined, Color(0xFFB88316), _Destination.sales),
    _ActionSpec('لیست فاکتورهای فروش', Icons.receipt_long_outlined, Color(0xFF0B7D78), _Destination.sales),
    _ActionSpec('لیست رسیدهای خرید', Icons.assignment_outlined, Color(0xFF7B3FA1), _Destination.sales),
    _ActionSpec('اسناد حسابداری', Icons.account_balance_outlined, Color(0xFF6D3C9C), _Destination.accounting),
    _ActionSpec('عملیات دریافت', Icons.payments_outlined, Color(0xFF278B62), _Destination.treasury),
    _ActionSpec('عملیات پرداخت', Icons.price_check_outlined, Color(0xFFC7473A), _Destination.treasury),
    _ActionSpec('حواله حساب‌ها', Icons.swap_horiz_rounded, Color(0xFFB78316), _Destination.treasury),
    _ActionSpec('موجودی انبار', Icons.inventory_2_outlined, Color(0xFF16877D), _Destination.sales),
    _ActionSpec('انتقال بین انبارها', Icons.local_shipping_outlined, Color(0xFF4F78A8), _Destination.sales),
  ];

  static const _definitions = <_ActionSpec>[
    _ActionSpec('حساب‌های تفصیلی', Icons.account_tree_outlined, Color(0xFF0B7D78), _Destination.accounting),
    _ActionSpec('بانک‌ها', Icons.account_balance_outlined, Color(0xFFB78316), _Destination.treasury),
    _ActionSpec('کالاها', Icons.inventory_2_outlined, Color(0xFFC7473A), _Destination.sales),
    _ActionSpec('انبارها', Icons.warehouse_outlined, Color(0xFF4F78A8), _Destination.sales),
    _ActionSpec('کدهای حسابداری', Icons.account_tree_outlined, Color(0xFFB78316), _Destination.accounting),
    _ActionSpec('تنظیمات', Icons.settings_outlined, Color(0xFF687386), _Destination.settings),
  ];

  static const _reports = <_ActionSpec>[
    _ActionSpec('گردش اشخاص', Icons.groups_outlined, Color(0xFF0B7D78), _Destination.reports),
    _ActionSpec('گردش بانک', Icons.account_balance_wallet_outlined, Color(0xFFB78316), _Destination.reports),
    _ActionSpec('گزارش هزینه', Icons.trending_down_rounded, Color(0xFFC7473A), _Destination.reports),
    _ActionSpec('گزارش درآمد', Icons.trending_up_rounded, Color(0xFF278B62), _Destination.reports),
    _ActionSpec('مرکز گزارش‌ها', Icons.analytics_outlined, Color(0xFF6D3C9C), _Destination.reports),
  ];

  Future<void> _logout(BuildContext context) async {
    try {
      if (!isDemoMode) {
        await ApiClient().logout(bearerToken: accessToken);
      }
    } catch (_) {
      // Local sign-out still proceeds if the server is unreachable.
    }

    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => LoginPage(localDatabase: localDatabase),
      ),
      (route) => false,
    );
  }

  void _open(BuildContext context, _Destination destination) {
    final Widget page = switch (destination) {
      _Destination.accounting => AccountingHomePage(
          companyId: companyId,
          accessToken: accessToken,
          localDatabase: localDatabase,
          isDemoMode: isDemoMode,
        ),
      _Destination.sales => SalesInventoryHomePage(
          companyId: companyId,
          accessToken: accessToken,
          localDatabase: localDatabase,
        ),
      _Destination.treasury => TreasuryHomePage(
          companyId: companyId,
          accessToken: accessToken,
          localDatabase: localDatabase,
        ),
      _Destination.reports => ReportsCenterPage(
          companyId: companyId,
          accessToken: accessToken,
          localDatabase: localDatabase,
        ),
      _Destination.settings => SettingsPage(
          role: role,
          companyId: companyId,
          accessToken: accessToken,
          localDatabase: localDatabase,
        ),
      _Destination.calendar => CalendarPage(
          companyId: companyId,
          accessToken: accessToken,
          localDatabase: localDatabase,
          isDemoMode: isDemoMode,
        ),
    };

    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F5F7),
        body: SafeArea(
          child: Column(
            children: [
              _TopBrandBar(
                displayName: displayName,
                role: role,
                isDemoMode: isDemoMode,
                compact: compact,
                onLogout: () => _logout(context),
              ),
              _MainNavigationBar(
                onOpen: (destination) => _open(context, destination),
              ),
              Expanded(
                child: _DashboardWorkspace(
                  displayName: displayName,
                  companyId: companyId,
                  localDatabase: localDatabase,
                  accountsSynced: accountsSynced,
                  isDemoMode: isDemoMode,
                  onOpen: (destination) => _open(context, destination),
                ),
              ),
              _DashboardFooter(
                isDemoMode: isDemoMode,
                accountsSynced: accountsSynced,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBrandBar extends StatelessWidget {
  const _TopBrandBar({
    required this.displayName,
    required this.role,
    required this.isDemoMode,
    required this.compact,
    required this.onLogout,
  });

  final String displayName;
  final String role;
  final bool isDemoMode;
  final bool compact;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: compact ? 66 : 78,
      padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE9EAED))),
      ),
      child: Row(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset(
                  'assets/branding/zarr.webp',
                  width: compact ? 40 : 48,
                  height: compact ? 40 : 48,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: compact ? 40 : 48,
                    height: compact ? 40 : 48,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF1C7),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.account_balance_rounded,
                      color: Color(0xFFB78316),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'زر | Zarr',
                    style: TextStyle(
                      fontSize: compact ? 17 : 20,
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFF343A40),
                    ),
                  ),
                  if (!compact)
                    const Text(
                      'نرم‌افزار حسابداری و مدیریت منابع',
                      style: TextStyle(fontSize: 11, color: Color(0xFF858B95)),
                    ),
                ],
              ),
            ],
          ),
          const Spacer(),
          if (!compact) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E8),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFF4E4BD)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isDemoMode ? Icons.science_outlined : Icons.business_outlined,
                    size: 18,
                    color: const Color(0xFFB78316),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    isDemoMode ? 'محیط آزمایشی' : 'محیط کاری',
                    style: const TextStyle(
                      color: Color(0xFF76540D),
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 24),
          ],
          CircleAvatar(
            radius: compact ? 18 : 21,
            backgroundColor: const Color(0xFFFFF1C7),
            child: const Icon(
              Icons.person_outline_rounded,
              color: Color(0xFF9B6B00),
            ),
          ),
          const SizedBox(width: 9),
          if (!compact)
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  style: const TextStyle(
                    color: Color(0xFF343A40),
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                Text(
                  _roleLabel(role),
                  style: const TextStyle(color: Color(0xFF858B95), fontSize: 11),
                ),
              ],
            ),
          IconButton(
            tooltip: 'خروج از حساب',
            onPressed: onLogout,
            icon: const Icon(Icons.logout_outlined, size: 20),
            color: const Color(0xFF858B95),
          ),
        ],
      ),
    );
  }

  static String _roleLabel(String role) {
    switch (role) {
      case 'Owner':
        return 'مالک مجموعه';
      case 'Administrator':
        return 'مدیر سیستم';
      case 'FinancialManager':
        return 'مدیر مالی';
      case 'Accountant':
        return 'حسابدار';
      case 'InventoryManager':
        return 'مدیر انبار';
      case 'Sales':
        return 'فروش';
      case 'Viewer':
        return 'فقط مشاهده';
      default:
        return role;
    }
  }
}

class _MainNavigationBar extends StatelessWidget {
  const _MainNavigationBar({required this.onOpen});

  final ValueChanged<_Destination> onOpen;

  static const _items = <_NavEntry>[
    _NavEntry('صفحه اصلی', Icons.home_rounded, null),
    _NavEntry('تقویم هوشمند', Icons.calendar_month_rounded, _Destination.calendar),
    _NavEntry('عملیات', Icons.flash_on_outlined, _Destination.sales),
    _NavEntry('تعاریف پایه', Icons.category_outlined, _Destination.accounting),
    _NavEntry('حسابداری', Icons.account_balance_outlined, _Destination.accounting),
    _NavEntry('بانک و صندوق', Icons.account_balance_wallet_outlined, _Destination.treasury),
    _NavEntry('گزارشات', Icons.bar_chart_rounded, _Destination.reports),
    _NavEntry('تنظیمات', Icons.settings_outlined, _Destination.settings),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 58,
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE9EAED))),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            for (var index = 0; index < _items.length; index++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: _TopNavButton(
                  item: _items[index],
                  selected: index == 0,
                  onTap: () {
                    final destination = _items[index].destination;
                    if (destination != null) onOpen(destination);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TopNavButton extends StatelessWidget {
  const _TopNavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavEntry item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? Colors.white : const Color(0xFF626A75);

    return Material(
      color: selected ? const Color(0xFFD89A08) : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: SizedBox(
          height: 43,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(item.icon, size: 19, color: foreground),
                const SizedBox(width: 8),
                Text(
                  item.label,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashboardWorkspace extends StatefulWidget {
  const _DashboardWorkspace({
    required this.displayName,
    required this.companyId,
    required this.localDatabase,
    required this.accountsSynced,
    required this.isDemoMode,
    required this.onOpen,
  });

  final String displayName;
  final String companyId;
  final LocalDatabase localDatabase;
  final bool accountsSynced;
  final bool isDemoMode;
  final ValueChanged<_Destination> onOpen;

  @override
  State<_DashboardWorkspace> createState() => _DashboardWorkspaceState();
}

class _DashboardWorkspaceState extends State<_DashboardWorkspace> {
  late Future<_LocalStatus> _statusFuture;

  @override
  void initState() {
    super.initState();
    _statusFuture = _loadStatus();
  }

  Future<_LocalStatus> _loadStatus() async {
    return _LocalStatus(
      cachedAccounts: await widget.localDatabase.cachedAccountCount(widget.companyId),
      pendingChanges: await widget.localDatabase.pendingOutboxCount(),
      unresolvedConflicts: await widget.localDatabase.unresolvedConflictCount(widget.companyId),
      demoDocuments: widget.isDemoMode
          ? await widget.localDatabase.demoDocumentCount(widget.companyId)
          : 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 1280;
        final padding = constraints.maxWidth < 760 ? 12.0 : 20.0;

        return Padding(
          padding: EdgeInsets.all(padding),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _WorkspaceWelcome(
                        displayName: widget.displayName,
                        isDemoMode: widget.isDemoMode,
                        accountsSynced: widget.accountsSynced,
                      ),
                      const SizedBox(height: 16),
                      FutureBuilder<_LocalStatus>(
                        future: _statusFuture,
                        builder: (context, snapshot) => _StatsStrip(
                          status: snapshot.data,
                          isDemoMode: widget.isDemoMode,
                        ),
                      ),
                      const SizedBox(height: 22),
                      _ActionSections(
                        desktop: desktop,
                        onOpen: widget.onOpen,
                      ),
                    ],
                  ),
                ),
              ),
              if (desktop) ...[
                const SizedBox(width: 14),
                SizedBox(
                  width: 224,
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        const _JalaliCalendar(),
                        const SizedBox(height: 12),
                        FutureBuilder<_LocalStatus>(
                          future: _statusFuture,
                          builder: (context, snapshot) => _SystemStatusCard(
                            status: snapshot.data,
                            isDemoMode: widget.isDemoMode,
                            accountsSynced: widget.accountsSynced,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _WorkspaceWelcome extends StatelessWidget {
  const _WorkspaceWelcome({
    required this.displayName,
    required this.isDemoMode,
    required this.accountsSynced,
  });

  final String displayName;
  final bool isDemoMode;
  final bool accountsSynced;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'داشبورد مدیریتی',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: const Color(0xFF303640),
                      fontWeight: FontWeight.w900,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'خوش آمدید، $displayName',
                style: const TextStyle(color: Color(0xFF7C838D), fontSize: 12),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: isDemoMode
                ? const Color(0xFFFFF4D6)
                : accountsSynced
                    ? const Color(0xFFE7F5ED)
                    : const Color(0xFFEAF0F8),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isDemoMode
                    ? Icons.science_outlined
                    : accountsSynced
                        ? Icons.cloud_done_outlined
                        : Icons.cloud_off_outlined,
                size: 17,
                color: isDemoMode
                    ? const Color(0xFF9A6B00)
                    : accountsSynced
                        ? const Color(0xFF278B62)
                        : const Color(0xFF53708F),
              ),
              const SizedBox(width: 6),
              Text(
                isDemoMode
                    ? 'حالت تست آفلاین'
                    : accountsSynced
                        ? 'همگام‌سازی برقرار'
                        : 'حافظه محلی فعال',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF555D68),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatsStrip extends StatelessWidget {
  const _StatsStrip({
    required this.status,
    required this.isDemoMode,
  });

  final _LocalStatus? status;
  final bool isDemoMode;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 9,
      runSpacing: 9,
      children: [
        const _StatCard(
          title: 'فروش امروز',
          value: '—',
          icon: Icons.trending_up_rounded,
          color: Color(0xFF278B62),
        ),
        const _StatCard(
          title: 'دریافتنی‌ها',
          value: '—',
          icon: Icons.account_balance_wallet_outlined,
          color: Color(0xFFD08C00),
        ),
        _StatCard(
          title: 'حساب‌های محلی',
          value: status?.cachedAccounts.toString() ?? '…',
          icon: Icons.storage_outlined,
          color: const Color(0xFF4F78A8),
        ),
        _StatCard(
          title: 'در انتظار همگام‌سازی',
          value: status?.pendingChanges.toString() ?? '…',
          icon: Icons.sync_rounded,
          color: const Color(0xFF7B3FA1),
        ),
        if (isDemoMode)
          _StatCard(
            title: 'اسناد آزمایشی',
            value: (status?.demoDocuments.toString() ?? '…') + '/500',
            icon: Icons.description_outlined,
            color: const Color(0xFFC7473A),
          ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 166,
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE9EAED)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withOpacity(.11),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF858B95),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: const TextStyle(
                    color: Color(0xFF303640),
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionSections extends StatelessWidget {
  const _ActionSections({
    required this.desktop,
    required this.onOpen,
  });

  final bool desktop;
  final ValueChanged<_Destination> onOpen;

  @override
  Widget build(BuildContext context) {
    if (desktop) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 154,
            child: _QuickLinkColumn(
              title: 'تعاریف پایه',
              items: DashboardPage._definitions,
              onOpen: onOpen,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _OperationsPanel(
              items: DashboardPage._operations,
              onOpen: onOpen,
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 154,
            child: _QuickLinkColumn(
              title: 'گزارشات',
              items: DashboardPage._reports,
              onOpen: onOpen,
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _OperationsPanel(
          items: DashboardPage._operations,
          onOpen: onOpen,
        ),
        const SizedBox(height: 20),
        _CompactActionGroup(
          title: 'تعاریف پایه',
          items: DashboardPage._definitions,
          onOpen: onOpen,
        ),
        const SizedBox(height: 20),
        _CompactActionGroup(
          title: 'گزارشات',
          items: DashboardPage._reports,
          onOpen: onOpen,
        ),
      ],
    );
  }
}

class _OperationsPanel extends StatelessWidget {
  const _OperationsPanel({
    required this.items,
    required this.onOpen,
  });

  final List<_ActionSpec> items;
  final ValueChanged<_Destination> onOpen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 760
            ? 4
            : constraints.maxWidth >= 520
                ? 3
                : 2;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SectionHeading(
              title: 'عملیات',
              subtitle: 'دسترسی سریع به کارهای روزمره',
            ),
            const SizedBox(height: 10),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                mainAxisExtent: 108,
              ),
              itemBuilder: (context, index) => _ActionTile(
                item: items[index],
                onTap: () => onOpen(items[index].destination),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _QuickLinkColumn extends StatelessWidget {
  const _QuickLinkColumn({
    required this.title,
    required this.items,
    required this.onOpen,
  });

  final String title;
  final List<_ActionSpec> items;
  final ValueChanged<_Destination> onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeading(title: title),
        const SizedBox(height: 10),
        for (final item in items) ...[
          _QuickLinkTile(
            item: item,
            onTap: () => onOpen(item.destination),
          ),
          const SizedBox(height: 7),
        ],
      ],
    );
  }
}

class _CompactActionGroup extends StatelessWidget {
  const _CompactActionGroup({
    required this.title,
    required this.items,
    required this.onOpen,
  });

  final String title;
  final List<_ActionSpec> items;
  final ValueChanged<_Destination> onOpen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 760 ? 3 : 2;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionHeading(title: title),
            const SizedBox(height: 9),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                mainAxisExtent: 76,
              ),
              itemBuilder: (context, index) => _QuickLinkTile(
                item: items[index],
                onTap: () => onOpen(items[index].destination),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.title,
    this.subtitle,
  });

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 24,
          decoration: BoxDecoration(
            color: const Color(0xFFD89A08),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Color(0xFF343A40),
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: const TextStyle(color: Color(0xFF9298A1), fontSize: 10),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.item,
    required this.onTap,
  });

  final _ActionSpec item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: item.color,
      borderRadius: BorderRadius.circular(11),
      elevation: 1,
      shadowColor: item.color.withOpacity(.18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [item.color, item.color.withOpacity(.88)],
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(item.icon, color: Colors.white, size: 29),
              const SizedBox(height: 8),
              Text(
                item.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickLinkTile extends StatelessWidget {
  const _QuickLinkTile({
    required this.item,
    required this.onTap,
  });

  final _ActionSpec item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: item.color,
      borderRadius: BorderRadius.circular(10),
      elevation: 1,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 76,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(item.icon, color: Colors.white, size: 25),
                const SizedBox(height: 5),
                Text(
                  item.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _JalaliCalendar extends StatefulWidget {
  const _JalaliCalendar();

  @override
  State<_JalaliCalendar> createState() => _JalaliCalendarState();
}

class _JalaliCalendarState extends State<_JalaliCalendar> {
  static const _months = <String>[
    'فروردین', 'اردیبهشت', 'خرداد', 'تیر', 'مرداد', 'شهریور',
    'مهر', 'آبان', 'آذر', 'دی', 'بهمن', 'اسفند',
  ];
  static const _weekdays = <String>['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];

  late int _year;
  late int _month;

  @override
  void initState() {
    super.initState();
    final today = JalaliDate.fromGregorian(DateTime.now());
    _year = today.year;
    _month = today.month;
  }

  void _changeMonth(int amount) {
    setState(() {
      _month += amount;
      if (_month > 12) {
        _month = 1;
        _year++;
      } else if (_month < 1) {
        _month = 12;
        _year--;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = JalaliDate.fromGregorian(DateTime.now());
    final firstDay = JalaliDate.toGregorian(_year, _month, 1);
    final nextMonth = _month == 12
        ? JalaliDate.toGregorian(_year + 1, 1, 1)
        : JalaliDate.toGregorian(_year, _month + 1, 1);
    final daysInMonth = nextMonth.difference(firstDay).inDays;
    final startOffset = (firstDay.weekday + 1) % 7;
    final cellCount = ((startOffset + daysInMonth + 6) ~/ 7) * 7;

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE9EAED)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(11, 10, 11, 12),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'ماه قبل',
                  onPressed: () => _changeMonth(-1),
                  icon: const Icon(Icons.chevron_right_rounded, size: 21),
                ),
                Expanded(
                  child: Text(
                    _months[_month - 1] + ' ' + _fa(_year),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF343A40),
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'ماه بعد',
                  onPressed: () => _changeMonth(1),
                  icon: const Icon(Icons.chevron_left_rounded, size: 21),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Row(
              children: [
                for (final day in _weekdays)
                  Expanded(
                    child: Center(
                      child: Text(
                        day,
                        style: const TextStyle(
                          color: Color(0xFF969CA5),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 7),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: cellCount,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisExtent: 31,
              ),
              itemBuilder: (context, index) {
                final day = index - startOffset + 1;
                if (day < 1 || day > daysInMonth) {
                  return const SizedBox.shrink();
                }

                final selected = today.year == _year &&
                    today.month == _month &&
                    today.day == day;

                return Center(
                  child: Container(
                    width: 27,
                    height: 27,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected ? const Color(0xFFD89A08) : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _fa(day),
                      style: TextStyle(
                        color: selected ? Colors.white : const Color(0xFF59616C),
                        fontSize: 10,
                        fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7E5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'امروز: ' + _fa(today.day) + ' ' + _months[today.month - 1] + ' ' + _fa(today.year),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF8A620B),
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SystemStatusCard extends StatelessWidget {
  const _SystemStatusCard({
    required this.status,
    required this.isDemoMode,
    required this.accountsSynced,
  });

  final _LocalStatus? status;
  final bool isDemoMode;
  final bool accountsSynced;

  @override
  Widget build(BuildContext context) {
    final connectionLabel = isDemoMode
        ? 'حالت آزمایشی آفلاین'
        : accountsSynced
            ? 'اتصال همگام‌سازی فعال'
            : 'استفاده از حافظه محلی';

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE9EAED)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SectionHeading(title: 'وضعیت سیستم'),
            const SizedBox(height: 13),
            Row(
              children: [
                Icon(
                  isDemoMode
                      ? Icons.science_outlined
                      : accountsSynced
                          ? Icons.cloud_done_outlined
                          : Icons.cloud_off_outlined,
                  color: isDemoMode
                      ? const Color(0xFFD08C00)
                      : accountsSynced
                          ? const Color(0xFF278B62)
                          : const Color(0xFF6E7F95),
                  size: 18,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    connectionLabel,
                    style: const TextStyle(
                      color: Color(0xFF555D68),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            _StatusLine(
              label: 'حساب‌های ذخیره‌شده',
              value: status?.cachedAccounts.toString() ?? '…',
              icon: Icons.account_tree_outlined,
            ),
            const SizedBox(height: 10),
            _StatusLine(
              label: 'در صف همگام‌سازی',
              value: status?.pendingChanges.toString() ?? '…',
              icon: Icons.sync_outlined,
            ),
            const SizedBox(height: 10),
            _StatusLine(
              label: 'تعارض‌های باز',
              value: status?.unresolvedConflicts.toString() ?? '…',
              icon: Icons.warning_amber_outlined,
            ),
            if (isDemoMode) ...[
              const SizedBox(height: 10),
              _StatusLine(
                label: 'اسناد دمو',
                value: (status?.demoDocuments.toString() ?? '…') + '/500',
                icon: Icons.description_outlined,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: const Color(0xFF9A7A32)),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: Color(0xFF858B95), fontSize: 10),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: Color(0xFF343A40),
            fontSize: 11,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }
}

class _DashboardFooter extends StatelessWidget {
  const _DashboardFooter({
    required this.isDemoMode,
    required this.accountsSynced,
  });

  final bool isDemoMode;
  final bool accountsSynced;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE9EAED))),
      ),
      child: Row(
        children: [
          const Text(
            'زر | نرم‌افزار حسابداری و مدیریت منابع',
            style: TextStyle(color: Color(0xFF9298A1), fontSize: 9),
          ),
          const Spacer(),
          Icon(
            isDemoMode
                ? Icons.science_outlined
                : accountsSynced
                    ? Icons.cloud_done_outlined
                    : Icons.storage_outlined,
            size: 13,
            color: const Color(0xFF9A7A32),
          ),
          const SizedBox(width: 5),
          Text(
            isDemoMode
                ? 'نسخه آزمایشی'
                : accountsSynced
                    ? 'همگام‌سازی فعال'
                    : 'حافظه محلی فعال',
            style: const TextStyle(color: Color(0xFF858B95), fontSize: 9),
          ),
        ],
      ),
    );
  }
}

class _LocalStatus {
  const _LocalStatus({
    required this.cachedAccounts,
    required this.pendingChanges,
    required this.unresolvedConflicts,
    required this.demoDocuments,
  });

  final int cachedAccounts;
  final int pendingChanges;
  final int unresolvedConflicts;
  final int demoDocuments;
}

class _ActionSpec {
  const _ActionSpec(this.label, this.icon, this.color, this.destination);

  final String label;
  final IconData icon;
  final Color color;
  final _Destination destination;
}

class _NavEntry {
  const _NavEntry(this.label, this.icon, this.destination);

  final String label;
  final IconData icon;
  final _Destination? destination;
}

String _fa(int value) {
  const digits = <String>['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
  return value
      .toString()
      .split('')
      .map((character) {
        final index = int.tryParse(character);
        return index == null ? character : digits[index];
      })
      .join();
}
