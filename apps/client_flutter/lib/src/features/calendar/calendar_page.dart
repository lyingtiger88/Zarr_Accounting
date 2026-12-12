import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/date/jalali_date.dart';
import '../../core/database/local_database.dart';
import '../../core/demo/demo_mode.dart';
import '../../core/sync/calendar_sync_service.dart';

class CalendarPage extends StatefulWidget {
  const CalendarPage({
    super.key,
    required this.companyId,
    required this.accessToken,
    required this.localDatabase,
    this.isDemoMode = false,
  });

  final String companyId;
  final String accessToken;
  final LocalDatabase localDatabase;
  final bool isDemoMode;

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  static const _months = <String>[
    'فروردین',
    'اردیبهشت',
    'خرداد',
    'تیر',
    'مرداد',
    'شهریور',
    'مهر',
    'آبان',
    'آذر',
    'دی',
    'بهمن',
    'اسفند',
  ];
  static const _weekdays = <String>['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];

  late final CalendarSyncService _sync;
  late int _year;
  late int _month;
  late DateTime _selectedDate;
  List<Map<String, dynamic>> _items = const [];
  Map<String, dynamic> _summary = const {};
  String _filter = 'همه';
  bool _loading = true;
  bool _offline = false;
  bool _busy = false;

  bool get _isDemo =>
      widget.isDemoMode ||
      DemoMode.isDemoToken(widget.accessToken) ||
      DemoMode.isDemoCompany(widget.companyId);

  @override
  void initState() {
    super.initState();
    _sync = CalendarSyncService(
      api: ApiClient(),
      localDatabase: widget.localDatabase,
    );
    final today = DateTime.now();
    final jalali = JalaliDate.fromGregorian(today);
    _year = jalali.year;
    _month = jalali.month;
    _selectedDate = DateTime(today.year, today.month, today.day);
    _loadMonth();
  }

  DateTime _monthStart() => JalaliDate.toGregorian(_year, _month, 1);

  DateTime _monthEnd() {
    final nextMonth = _month == 12
        ? JalaliDate.toGregorian(_year + 1, 1, 1)
        : JalaliDate.toGregorian(_year, _month + 1, 1);
    return nextMonth.subtract(const Duration(days: 1));
  }

  Future<void> _loadMonth() async {
    if (mounted) setState(() => _loading = true);
    try {
      final overview = await _sync.loadOverview(
        companyId: widget.companyId,
        accessToken: widget.accessToken,
        from: _monthStart(),
        to: _monthEnd(),
      );
      final items = (overview['items'] as List<dynamic>? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .where((item) => item['isDeleted'] != true)
          .toList()
        ..sort(_compareItems);
      if (!mounted) return;
      setState(() {
        _items = items;
        _summary = Map<String, dynamic>.from(
          overview['summary'] as Map? ?? const {},
        );
        _offline = overview['offline'] == true;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('بارگذاری تقویم انجام نشد. دوباره تلاش کنید.');
    }
  }

  int _compareItems(Map<String, dynamic> a, Map<String, dynamic> b) {
    final dateCompare = (a['eventDate']?.toString() ?? '')
        .compareTo(b['eventDate']?.toString() ?? '');
    if (dateCompare != 0) return dateCompare;
    return (a['startTime']?.toString() ?? '')
        .compareTo(b['startTime']?.toString() ?? '');
  }

  void _moveMonth(int amount) {
    setState(() {
      _month += amount;
      if (_month > 12) {
        _month = 1;
        _year++;
      } else if (_month < 1) {
        _month = 12;
        _year--;
      }
      _selectedDate = _monthStart();
    });
    _loadMonth();
  }

  void _goToday() {
    final today = DateTime.now();
    final jalali = JalaliDate.fromGregorian(today);
    setState(() {
      _year = jalali.year;
      _month = jalali.month;
      _selectedDate = DateTime(today.year, today.month, today.day);
    });
    _loadMonth();
  }

  Future<void> _addEvent() async {
    await _editEvent();
  }

  Future<void> _editEvent([Map<String, dynamic>? event]) async {
    if (_busy) return;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => CalendarEventEditor(
        initialDate: event == null
            ? _selectedDate
            : DateTime.parse(event['eventDate'].toString()),
        initialEvent: event,
      ),
    );
    if (result == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await widget.localDatabase.saveCalendarEvent(
        companyId: widget.companyId,
        payload: result,
        localOnly: _isDemo,
      );
      final date = DateTime.parse(result['eventDate'].toString());
      final jalali = JalaliDate.fromGregorian(date);
      setState(() {
        _year = jalali.year;
        _month = jalali.month;
        _selectedDate = DateTime(date.year, date.month, date.day);
      });
      await _loadMonth();
      if (!_isDemo) {
        _message('رویداد ذخیره شد؛ همگام‌سازی در پس‌زمینه انجام می‌شود.');
      }
    } catch (error) {
      _message('ذخیره رویداد انجام نشد: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _completeEvent(Map<String, dynamic> event) async {
    final updated = Map<String, dynamic>.from(event)
      ..['status'] = 'Completed';
    await widget.localDatabase.saveCalendarEvent(
      companyId: widget.companyId,
      payload: updated,
      localOnly: _isDemo,
    );
    await _loadMonth();
  }

  Future<void> _deleteEvent(Map<String, dynamic> event) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف رویداد'),
        content: Text('«${event['title']}» حذف شود؟'),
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
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await widget.localDatabase.deleteCalendarEvent(
      companyId: widget.companyId,
      eventId: event['id'].toString(),
      localOnly: _isDemo,
    );
    await _loadMonth();
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(value)),
    );
  }

  List<Map<String, dynamic>> get _selectedItems {
    final key = _dateKey(_selectedDate);
    return _items.where((item) {
      if (item['eventDate']?.toString() != key) return false;
      if (_filter == 'مالی') {
        return item['type'] == 'FinancialCommitment' ||
            item['type'] == 'FinancialActivity' ||
            item['type'] == 'SalesActivity' ||
            item['type'] == 'PurchaseActivity';
      }
      if (_filter == 'کارها') {
        return item['type'] == 'Task' || item['type'] == 'Appointment';
      }
      if (_filter == 'یادآورها') {
        return item['type'] == 'Reminder' ||
            item['reminderMinutesBefore'] != null;
      }
      return true;
    }).toList(growable: false);
  }

  List<Map<String, dynamic>> get _remindersDue {
    final now = DateTime.now();
    return _items.where((item) {
      if (item['sourceType'] != 'User' ||
          item['status'] != 'Open' ||
          item['reminderMinutesBefore'] == null) {
        return false;
      }
      final eventDate = DateTime.tryParse(item['eventDate']?.toString() ?? '');
      if (eventDate == null) return false;
      final time = (item['startTime']?.toString() ?? '09:00').split(':');
      final hour = int.tryParse(time.first) ?? 9;
      final minute = time.length > 1 ? int.tryParse(time[1]) ?? 0 : 0;
      final due = DateTime(
        eventDate.year,
        eventDate.month,
        eventDate.day,
        hour,
        minute,
      );
      final reminderAt = due.subtract(
        Duration(minutes: (item['reminderMinutesBefore'] as num).toInt()),
      );
      return !now.isBefore(reminderAt) && now.isBefore(due);
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 1120;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F5F7),
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: _loading && _items.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : RefreshIndicator(
                        onRefresh: _loadMonth,
                        child: SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.all(width < 700 ? 12 : 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_remindersDue.isNotEmpty) ...[
                                _ReminderBanner(items: _remindersDue),
                                const SizedBox(height: 14),
                              ],
                              _SummaryStrip(summary: _summary),
                              const SizedBox(height: 18),
                              if (desktop)
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: _buildMonthCard()),
                                    const SizedBox(width: 16),
                                    SizedBox(
                                      width: 370,
                                      child: _buildSelectedDayPanel(),
                                    ),
                                  ],
                                )
                              else ...[
                                _buildMonthCard(),
                                const SizedBox(height: 16),
                                _buildSelectedDayPanel(),
                              ],
                              const SizedBox(height: 16),
                              _buildLegend(),
                            ],
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final compact = MediaQuery.sizeOf(context).width < 560;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE9EAED))),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'بازگشت',
            onPressed: () {
              Navigator.of(context).maybePop();
            },
            icon: const Icon(Icons.arrow_forward_rounded),
          ),
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3D4),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.calendar_month_rounded,
              color: Color(0xFFB78316),
              size: 23,
            ),
          ),
          const SizedBox(width: 11),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'تقویم هوشمند مدیریتی',
                  style: TextStyle(
                    color: Color(0xFF303640),
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'رویدادها، تعهدات مالی و جریان نقدی',
                  style: TextStyle(color: Color(0xFF858B95), fontSize: 11),
                ),
              ],
            ),
          ),
          if (_offline)
            const Tooltip(
              message: 'نمایش اطلاعات ذخیره‌شده؛ اتصال سرور در دسترس نیست',
              child: Icon(Icons.cloud_off_rounded, color: Color(0xFFB78316)),
            )
          else if (!_isDemo)
            const Tooltip(
              message: 'اطلاعات با سرور همگام است',
              child: Icon(Icons.cloud_done_rounded, color: Color(0xFF278B62)),
            ),
          const SizedBox(width: 8),
          if (compact)
            IconButton.filled(
              tooltip: 'رویداد جدید',
              onPressed: _busy ? null : _addEvent,
              icon: const Icon(Icons.add_rounded),
            )
          else
            FilledButton.icon(
              onPressed: _busy ? null : _addEvent,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('رویداد جدید'),
            ),
        ],
      ),
    );
  }

  Widget _buildMonthCard() {
    final firstDay = _monthStart();
    final nextMonth = _month == 12
        ? JalaliDate.toGregorian(_year + 1, 1, 1)
        : JalaliDate.toGregorian(_year, _month + 1, 1);
    final daysInMonth = nextMonth.difference(firstDay).inDays;
    final startOffset = (firstDay.weekday + 1) % 7;
    final cellCount = ((startOffset + daysInMonth + 6) ~/ 7) * 7;

    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'ماه قبل',
                onPressed: () => _moveMonth(-1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
              Expanded(
                child: Text(
                  '${_months[_month - 1]} ${_fa(_year)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF303640),
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'ماه بعد',
                onPressed: () => _moveMonth(1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              TextButton(
                onPressed: _goToday,
                child: const Text('امروز'),
              ),
              IconButton(
                tooltip: 'به‌روزرسانی',
                onPressed: _loadMonth,
                icon: const Icon(Icons.refresh_rounded, size: 19),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final day in _weekdays)
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        day,
                        style: const TextStyle(
                          color: Color(0xFF9298A1),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cellCount,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: 68,
              crossAxisSpacing: 4,
              mainAxisSpacing: 4,
            ),
            itemBuilder: (context, index) {
              final day = index - startOffset + 1;
              if (day < 1 || day > daysInMonth) {
                return const SizedBox.shrink();
              }
              final date = DateTime(firstDay.year, firstDay.month, day);
              final key = _dateKey(date);
              final dayItems = _items
                  .where((item) => item['eventDate']?.toString() == key)
                  .toList(growable: false);
              final selected = _sameDay(date, _selectedDate);
              final today = _sameDay(date, DateTime.now());

              return Material(
                color: selected
                    ? const Color(0xFFFFF3D4)
                    : const Color(0xFFF8F9FA),
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => setState(() => _selectedDate = date),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: selected
                            ? const Color(0xFFD89A08)
                            : today
                                ? const Color(0xFFE7C46B)
                                : const Color(0xFFEDEFF2),
                        width: selected || today ? 1.2 : 0.7,
                      ),
                    ),
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _fa(day),
                          style: TextStyle(
                            color: selected
                                ? const Color(0xFF9B6B00)
                                : const Color(0xFF4F5661),
                            fontWeight: selected || today
                                ? FontWeight.w900
                                : FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                        const Spacer(),
                        if (dayItems.isNotEmpty)
                          Row(
                            children: [
                              for (final item in dayItems.take(3))
                                Container(
                                  width: 6,
                                  height: 6,
                                  margin: const EdgeInsets.only(left: 3),
                                  decoration: BoxDecoration(
                                    color: _eventColor(item),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              if (dayItems.length > 3)
                                Text(
                                  '+${_fa(dayItems.length - 3)}',
                                  style: const TextStyle(
                                    color: Color(0xFF858B95),
                                    fontSize: 8,
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final value in ['همه', 'مالی', 'کارها', 'یادآورها'])
                ChoiceChip(
                  label: Text(value),
                  selected: _filter == value,
                  onSelected: (_) => setState(() => _filter = value),
                  selectedColor: const Color(0xFFFFE9B2),
                  labelStyle: TextStyle(
                    fontSize: 11,
                    color: _filter == value
                        ? const Color(0xFF805900)
                        : const Color(0xFF626A75),
                    fontWeight: FontWeight.w700,
                  ),
                  side: BorderSide(
                    color: _filter == value
                        ? const Color(0xFFE4B64B)
                        : const Color(0xFFE5E8EC),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedDayPanel() {
    final selectedJalali = JalaliDate.fromGregorian(_selectedDate);
    final dayItems = _selectedItems;

    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'برنامه روز',
                      style: TextStyle(
                        color: Color(0xFF858B95),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_fa(selectedJalali.day)} ${_months[selectedJalali.month - 1]} ${_fa(selectedJalali.year)}',
                      style: const TextStyle(
                        color: Color(0xFF303640),
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'افزودن رویداد در این روز',
                onPressed: _addEvent,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          const Divider(height: 22),
          if (dayItems.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  Icon(
                    Icons.event_available_outlined,
                    color: Color(0xFFB7BEC7),
                    size: 34,
                  ),
                  SizedBox(height: 9),
                  Text(
                    'برای این روز رویدادی ثبت نشده است.',
                    style: TextStyle(color: Color(0xFF858B95), fontSize: 12),
                  ),
                ],
              ),
            )
          else
            for (final item in dayItems) ...[
              _CalendarEventTile(
                item: item,
                onTap: () {
                  if (item['isReadOnly'] == true) {
                    _showSystemEvent(item);
                  } else {
                    _editEvent(item);
                  }
                },
                onComplete: item['sourceType'] == 'User' &&
                        item['status'] == 'Open'
                    ? () => _completeEvent(item)
                    : null,
                onDelete: item['sourceType'] == 'User'
                    ? () => _deleteEvent(item)
                    : null,
              ),
              const SizedBox(height: 8),
            ],
          if (_offline)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'در حالت آفلاین، تغییرات پس از برقراری اتصال همگام می‌شوند.',
                style: TextStyle(color: Color(0xFF9A6B00), fontSize: 10),
              ),
            ),
        ],
      ),
    );
  }

  void _showSystemEvent(Map<String, dynamic> item) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(item['title']?.toString() ?? 'رویداد مالی'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if ((item['description']?.toString() ?? '').isNotEmpty)
              Text(item['description'].toString()),
            const SizedBox(height: 10),
            if (item['amount'] is num)
              Text('مبلغ: ${_money(item['amount'] as num)} ${item['currencyCode'] ?? ''}'),
            const SizedBox(height: 8),
            const Text(
              'این مورد از اسناد مالی زر ساخته شده و از داخل تقویم قابل ویرایش نیست.',
              style: TextStyle(color: Color(0xFF858B95), fontSize: 11),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('بستن'),
          ),
        ],
      ),
    );
  }

  Widget _buildLegend() {
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: const [
        _LegendItem(color: Color(0xFF278B62), label: 'دریافت / ورودی'),
        _LegendItem(color: Color(0xFFC7473A), label: 'پرداخت / خروجی'),
        _LegendItem(color: Color(0xFF4F78A8), label: 'کار و وظیفه'),
        _LegendItem(color: Color(0xFF7B3FA1), label: 'قرار ملاقات'),
        _LegendItem(color: Color(0xFFD08C00), label: 'یادآوری'),
        _LegendItem(color: Color(0xFF16877D), label: 'فعالیت ثبت‌شده'),
      ],
    );
  }

  Color _eventColor(Map<String, dynamic> item) {
    final type = item['type']?.toString() ?? '';
    final direction = item['financialDirection']?.toString() ?? '';
    if (direction == 'Incoming') return const Color(0xFF278B62);
    if (direction == 'Outgoing') return const Color(0xFFC7473A);
    switch (type) {
      case 'Task':
        return const Color(0xFF4F78A8);
      case 'Appointment':
        return const Color(0xFF7B3FA1);
      case 'Reminder':
        return const Color(0xFFD08C00);
      case 'FinancialCommitment':
        return const Color(0xFF278B62);
      case 'SalesActivity':
      case 'PurchaseActivity':
        return const Color(0xFF16877D);
      case 'PurchaseDelivery':
        return const Color(0xFF7A8796);
      default:
        return const Color(0xFF687386);
    }
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _dateKey(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  String _fa(int value) {
    const digits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
    return value
        .toString()
        .split('')
        .map((character) {
          final index = int.tryParse(character);
          return index == null ? character : digits[index];
        })
        .join();
  }

  String _money(num value) {
    final raw = value.round().toString();
    final grouped = raw.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => ',',
    );
    return grouped
        .split('')
        .map((character) {
          final digit = int.tryParse(character);
          if (digit == null) return character;
          const digits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
          return digits[digit];
        })
        .join();
  }
}

class CalendarEventEditor extends StatefulWidget {
  const CalendarEventEditor({
    super.key,
    required this.initialDate,
    this.initialEvent,
  });

  final DateTime initialDate;
  final Map<String, dynamic>? initialEvent;

  @override
  State<CalendarEventEditor> createState() => _CalendarEventEditorState();
}

class _CalendarEventEditorState extends State<CalendarEventEditor> {
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _date;
  late final TextEditingController _startTime;
  late final TextEditingController _endTime;
  late final TextEditingController _amount;
  late final TextEditingController _currency;
  late String _type;
  late String _direction;
  late bool _allDay;
  late int _reminder;

  @override
  void initState() {
    super.initState();
    final event = widget.initialEvent;
    final jalali = JalaliDate.fromGregorian(widget.initialDate);
    _title = TextEditingController(text: event?['title']?.toString() ?? '');
    _description = TextEditingController(
      text: event?['description']?.toString() ?? '',
    );
    _date = TextEditingController(
      text: event?['eventDate'] == null
          ? jalali.formatted
          : _jalaliString(DateTime.parse(event!['eventDate'].toString())),
    );
    _startTime = TextEditingController(
      text: event?['startTime']?.toString() ?? '09:00',
    );
    _endTime = TextEditingController(
      text: event?['endTime']?.toString() ?? '',
    );
    _amount = TextEditingController(
      text: event?['amount']?.toString() ?? '',
    );
    _currency = TextEditingController(
      text: event?['currencyCode']?.toString() ?? 'IRR',
    );
    _type = event?['type']?.toString() ?? 'Task';
    _direction = event?['financialDirection']?.toString() ?? 'Incoming';
    _allDay = event?['isAllDay'] as bool? ?? true;
    _reminder =
        (event?['reminderMinutesBefore'] as num?)?.toInt() ?? 15;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _date.dispose();
    _startTime.dispose();
    _endTime.dispose();
    _amount.dispose();
    _currency.dispose();
    super.dispose();
  }

  String _jalaliString(DateTime date) =>
      JalaliDate.fromGregorian(date).formatted;

  DateTime? _parseJalaliDate(String value) {
    final parts = _latinDigits(value.trim()).split(RegExp(r'[/.-]'));
    if (parts.length != 3) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null ||
        month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }
    try {
      final gregorian = JalaliDate.toGregorian(year, month, day);
      final check = JalaliDate.fromGregorian(gregorian);
      if (check.year != year || check.month != month || check.day != day) {
        return null;
      }
      return DateTime(gregorian.year, gregorian.month, gregorian.day);
    } catch (_) {
      return null;
    }
  }

  String _latinDigits(String value) {
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    var result = value;
    for (var index = 0; index < 10; index++) {
      result = result.replaceAll(persian[index], '$index');
      result = result.replaceAll(arabic[index], '$index');
    }
    return result;
  }

  void _save() {
    final title = _title.text.trim();
    final date = _parseJalaliDate(_date.text);
    if (title.isEmpty || date == null) {
      _showError('عنوان و تاریخ شمسی معتبر را وارد کنید.');
      return;
    }

    final isCommitment = _type == 'FinancialCommitment';
    final amount = num.tryParse(_latinDigits(_amount.text).replaceAll(',', ''));
    if (isCommitment && (amount == null || amount <= 0)) {
      _showError('برای تعهد مالی، مبلغ معتبر و بزرگ‌تر از صفر وارد کنید.');
      return;
    }

    final start = _allDay ? null : _latinDigits(_startTime.text.trim());
    final end = _allDay || _endTime.text.trim().isEmpty
        ? null
        : _latinDigits(_endTime.text.trim());
    final timePattern = RegExp(r'^([01]?\d|2[0-3]):[0-5]\d$');
    if (start != null && !timePattern.hasMatch(start)) {
      _showError('ساعت شروع را به شکل 09:30 وارد کنید.');
      return;
    }
    if (end != null && !timePattern.hasMatch(end)) {
      _showError('ساعت پایان را به شکل 10:30 وارد کنید.');
      return;
    }

    final dateKey =
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    final existing = widget.initialEvent;
    Navigator.pop(context, <String, dynamic>{
      'id': existing?['id'],
      'title': title,
      'description': _description.text.trim().isEmpty
          ? null
          : _description.text.trim(),
      'type': _type,
      'status': existing?['status']?.toString() ?? 'Open',
      'eventDate': dateKey,
      'startTime': start,
      'endTime': end,
      'isAllDay': _allDay,
      'reminderMinutesBefore': _reminder < 0 ? null : _reminder,
      'amount': isCommitment ? amount : null,
      'currencyCode': isCommitment ? _currency.text.trim().toUpperCase() : null,
      'financialDirection': isCommitment ? _direction : 'None',
      'linkedEntityType': existing?['linkedEntityType'],
      'linkedEntityId': existing?['linkedEntityId'],
      'assignedToUserId': existing?['assignedToUserId'],
      'revision': (existing?['revision'] as num?)?.toInt() ?? 0,
    });
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text(
          widget.initialEvent == null ? 'ثبت رویداد جدید' : 'ویرایش رویداد',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _title,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'عنوان رویداد *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _description,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'توضیحات'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _date,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    labelText: 'تاریخ شمسی',
                    hintText: '۱۴۰۵/۰۹/۲۰',
                    prefixIcon: Icon(Icons.calendar_today_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _type,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'نوع رویداد'),
                  items: const [
                    DropdownMenuItem(value: 'Task', child: Text('وظیفه / کار')),
                    DropdownMenuItem(value: 'Appointment', child: Text('قرار ملاقات')),
                    DropdownMenuItem(value: 'Reminder', child: Text('یادآوری')),
                    DropdownMenuItem(
                      value: 'FinancialCommitment',
                      child: Text('تعهد مالی / پیش‌بینی جریان نقدی'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _type = value);
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _allDay,
                  title: const Text('رویداد تمام‌روز'),
                  onChanged: (value) => setState(() => _allDay = value),
                ),
                if (!_allDay) ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _startTime,
                          textDirection: TextDirection.ltr,
                          keyboardType: TextInputType.datetime,
                          decoration: const InputDecoration(
                            labelText: 'ساعت شروع',
                            hintText: '09:00',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _endTime,
                          textDirection: TextDirection.ltr,
                          keyboardType: TextInputType.datetime,
                          decoration: const InputDecoration(
                            labelText: 'ساعت پایان',
                            hintText: '10:00',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                DropdownButtonFormField<int>(
                  initialValue: _reminder,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'یادآوری قبل از رویداد'),
                  items: const [
                    DropdownMenuItem(value: -1, child: Text('بدون یادآوری')),
                    DropdownMenuItem(value: 0, child: Text('در زمان رویداد')),
                    DropdownMenuItem(value: 5, child: Text('۵ دقیقه قبل')),
                    DropdownMenuItem(value: 15, child: Text('۱۵ دقیقه قبل')),
                    DropdownMenuItem(value: 30, child: Text('۳۰ دقیقه قبل')),
                    DropdownMenuItem(value: 60, child: Text('۱ ساعت قبل')),
                    DropdownMenuItem(value: 1440, child: Text('۱ روز قبل')),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _reminder = value);
                  },
                ),
                if (_type == 'FinancialCommitment') ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _amount,
                          keyboardType: TextInputType.number,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(labelText: 'مبلغ تعهد'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _currency,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(labelText: 'ارز'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _direction,
                    decoration: const InputDecoration(labelText: 'جهت جریان نقدی'),
                    items: const [
                      DropdownMenuItem(value: 'Incoming', child: Text('ورودی / دریافت')),
                      DropdownMenuItem(value: 'Outgoing', child: Text('خروجی / پرداخت')),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _direction = value);
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('انصراف'),
          ),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('ذخیره'),
          ),
        ],
      ),
    );
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({required this.summary});

  final Map<String, dynamic> summary;

  @override
  Widget build(BuildContext context) {
    final cards = <_SummaryData>[
      _SummaryData(
        'ورودی برنامه‌ریزی‌شده',
        _formatCurrencyTotals(summary['plannedIncoming']),
        Icons.south_west_rounded,
        const Color(0xFF278B62),
      ),
      _SummaryData(
        'خروجی برنامه‌ریزی‌شده',
        _formatCurrencyTotals(summary['plannedOutgoing']),
        Icons.north_east_rounded,
        const Color(0xFFC7473A),
      ),
      _SummaryData(
        'دریافت ثبت‌شده',
        _formatCurrencyTotals(summary['actualReceipts']),
        Icons.download_rounded,
        const Color(0xFF16877D),
      ),
      _SummaryData(
        'پرداخت ثبت‌شده',
        _formatCurrencyTotals(summary['actualPayments']),
        Icons.upload_rounded,
        const Color(0xFFB78316),
      ),
    ];

    return Wrap(
      spacing: 9,
      runSpacing: 9,
      children: [
        for (final card in cards)
          _SummaryCard(data: card),
        _CountSummaryCard(
          title: 'وظایف باز',
          value: (summary['openTasks'] as num?)?.toInt() ?? 0,
          icon: Icons.task_alt_rounded,
          color: const Color(0xFF4F78A8),
        ),
        _CountSummaryCard(
          title: 'تعهدات معوق',
          value: (summary['overdueCommitments'] as num?)?.toInt() ?? 0,
          icon: Icons.warning_amber_rounded,
          color: const Color(0xFFC7473A),
        ),
      ],
    );
  }
}

class _SummaryData {
  const _SummaryData(this.title, this.value, this.icon, this.color);

  final String title;
  final String value;
  final IconData icon;
  final Color color;
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.data});

  final _SummaryData data;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 184,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE9EAED)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: data.color.withOpacity(.1),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(data.icon, color: data.color, size: 19),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF858B95),
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  data.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF303640),
                    fontSize: 13,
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

class _CountSummaryCard extends StatelessWidget {
  const _CountSummaryCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String title;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 150,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE9EAED)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: Color(0xFF858B95), fontSize: 9)),
                const SizedBox(height: 3),
                Text(
                  _persian(value),
                  style: const TextStyle(color: Color(0xFF303640), fontWeight: FontWeight.w900, fontSize: 15),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CalendarEventTile extends StatelessWidget {
  const _CalendarEventTile({
    required this.item,
    required this.onTap,
    this.onComplete,
    this.onDelete,
  });

  final Map<String, dynamic> item;
  final VoidCallback onTap;
  final VoidCallback? onComplete;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final type = item['type']?.toString() ?? '';
    final direction = item['financialDirection']?.toString() ?? '';
    final color = direction == 'Incoming'
        ? const Color(0xFF278B62)
        : direction == 'Outgoing'
            ? const Color(0xFFC7473A)
            : type == 'Appointment'
                ? const Color(0xFF7B3FA1)
                : type == 'Reminder'
                    ? const Color(0xFFD08C00)
                    : type == 'Task'
                        ? const Color(0xFF4F78A8)
                        : const Color(0xFF16877D);
    final icon = type == 'FinancialCommitment'
        ? Icons.account_balance_wallet_outlined
        : type == 'FinancialActivity'
            ? Icons.payments_outlined
            : type == 'SalesActivity'
                ? Icons.point_of_sale_rounded
                : type == 'PurchaseActivity'
                    ? Icons.shopping_bag_outlined
                    : type == 'PurchaseDelivery'
                        ? Icons.local_shipping_outlined
                        : type == 'Appointment'
                            ? Icons.people_alt_outlined
                            : type == 'Reminder'
                                ? Icons.notifications_active_outlined
                                : Icons.task_alt_rounded;
    final readOnly = item['isReadOnly'] == true;
    final status = item['status']?.toString() ?? 'Open';

    return Material(
      color: const Color(0xFFFAFBFC),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withOpacity(.11),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, color: color, size: 19),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item['title']?.toString() ?? 'رویداد',
                      style: TextStyle(
                        color: status == 'Completed'
                            ? const Color(0xFF9298A1)
                            : const Color(0xFF343A40),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        decoration: status == 'Completed'
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    if (item['startTime'] != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        item['startTime'].toString(),
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(color: Color(0xFF858B95), fontSize: 10),
                      ),
                    ],
                    if (item['amount'] is num) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${_formatMoney(item['amount'] as num)} ${item['currencyCode'] ?? ''}',
                        style: TextStyle(
                          color: color,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                    if (readOnly)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text(
                          'از اسناد ثبت‌شده زر',
                          style: TextStyle(color: Color(0xFF9298A1), fontSize: 9),
                        ),
                      ),
                  ],
                ),
              ),
              if (onComplete != null)
                IconButton(
                  tooltip: 'انجام شد',
                  visualDensity: VisualDensity.compact,
                  onPressed: onComplete,
                  icon: const Icon(
                    Icons.check_circle_outline_rounded,
                    color: Color(0xFF278B62),
                    size: 19,
                  ),
                ),
              if (onDelete != null)
                IconButton(
                  tooltip: 'حذف',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFF9298A1),
                    size: 19,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReminderBanner extends StatelessWidget {
  const _ReminderBanner({required this.items});

  final List<Map<String, dynamic>> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5DD),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF1D99F)),
      ),
      child: Row(
        children: [
          const Icon(Icons.notifications_active_outlined, color: Color(0xFF9A6B00)),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              'یادآوری نزدیک: ${items.map((item) => item['title']).take(2).join('، ')}',
              style: const TextStyle(
                color: Color(0xFF76540D),
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            _persian(items.length),
            style: const TextStyle(color: Color(0xFF76540D), fontWeight: FontWeight.w900),
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(color: Color(0xFF858B95), fontSize: 10)),
      ],
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE9EAED)),
      ),
      child: child,
    );
  }
}

String _formatCurrencyTotals(dynamic values) {
  if (values is! List || values.isEmpty) return '—';
  final formatted = values.map((value) {
    final item = Map<String, dynamic>.from(value as Map);
    final amount = (item['amount'] as num?) ?? 0;
    final currency = item['currencyCode']?.toString() ?? '';
    return '${_formatMoney(amount)} $currency'.trim();
  }).toList(growable: false);
  if (formatted.length > 2) {
    return '${formatted.take(2).join(' · ')} · +${_persian(formatted.length - 2)} ارز';
  }
  return formatted.join(' · ');
}

String _formatMoney(num value) {
  final raw = value.round().toString();
  final grouped = raw.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => ',',
  );
  return _persianString(grouped);
}

String _persian(int value) => _persianString(value.toString());

String _persianString(String value) {
  const digits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
  return value
      .split('')
      .map((character) {
        final index = int.tryParse(character);
        return index == null ? character : digits[index];
      })
      .join();
}
