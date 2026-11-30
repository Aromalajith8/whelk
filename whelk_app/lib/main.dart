import 'dart:ui';
import 'package:flutter/material.dart';
import 'core/theme/whelk_theme.dart';
import 'core/usb_otg_service.dart';
import 'modules/dashboard/dashboard_screen.dart';

void main() => runApp(const WhelkApp());

class WhelkApp extends StatelessWidget {
  const WhelkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'whelk',
      debugShowCheckedModeBanner: false,
      theme: WhelkTheme.dark(),
      home: const WhelkShell(),
    );
  }
}

class _ModuleItem {
  final String title;
  final IconData icon;
  final String subtitle;

  const _ModuleItem(this.title, this.icon, this.subtitle);
}

class WhelkShell extends StatefulWidget {
  const WhelkShell({super.key});

  @override
  State<WhelkShell> createState() => _WhelkShellState();
}

class _WhelkShellState extends State<WhelkShell> {
  final UsbOtgService _usbService = UsbOtgService();
  int _selectedIndex = 0;

  static const _modules = [
    _ModuleItem('Dashboard', Icons.dashboard_outlined, 'Engine & USB overview'),
    _ModuleItem('Terminal', Icons.terminal_rounded, 'Interactive rootless Debian shell'),
    _ModuleItem('Wi-Fi', Icons.wifi_find_rounded, 'OTG monitor mode, handshakes, MAC'),
    _ModuleItem('Network', Icons.lan_outlined, 'LAN discovery & Nmap'),
    _ModuleItem('Web Scanner', Icons.language_rounded, 'Nuclei vulnerability scanner'),
    _ModuleItem('Arsenal', Icons.construction_rounded, 'Custom tools, Hydra, Metasploit'),
    _ModuleItem('GeoMac', Icons.map_outlined, 'OpenStreetMap BSSID mapper'),
    _ModuleItem('Core Manager', Icons.storage_rounded, 'Debian RootFS & UML/QEMU engine'),
  ];

  @override
  void initState() {
    super.initState();
    _usbService.refresh();
  }

  @override
  void dispose() {
    _usbService.dispose();
    super.dispose();
  }

  void _selectModule(int index) {
    setState(() => _selectedIndex = index);
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final current = _modules[_selectedIndex];

    return LucentBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Row(
            children: [
              const Text('whelk'),
              Text(
                '  //  ${current.title.toLowerCase()}',
                style: WhelkTheme.mono(size: 13, color: WhelkColors.vermilion, weight: FontWeight.w600),
              ),
            ],
          ),
        ),
        drawer: ClipRRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: NavigationDrawer(
              backgroundColor: WhelkColors.obsidian.withValues(alpha: 0.78),
              indicatorColor: WhelkColors.vermilion.withValues(alpha: 0.22),
              selectedIndex: _selectedIndex,
              onDestinationSelected: _selectModule,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 24, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'whelk',
                            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: 0.5),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            width: 7,
                            height: 14,
                            decoration: BoxDecoration(
                              color: WhelkColors.vermilion,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('rootless linux suite', style: WhelkTheme.mono(size: 11)),
                    ],
                  ),
                ),
                Divider(color: WhelkColors.cream.withValues(alpha: 0.1)),
                ..._modules.map(
                  (m) => NavigationDrawerDestination(
                    icon: Icon(m.icon, color: WhelkColors.mutedCream),
                    selectedIcon: Icon(m.icon, color: WhelkColors.vermilion),
                    label: Text(m.title),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_selectedIndex == 0) {
      return DashboardScreen(
        usbService: _usbService,
        onOpenCoreManager: () => setState(() => _selectedIndex = 7),
        onOpenTerminal: () => setState(() => _selectedIndex = 1),
      );
    }

    final mod = _modules[_selectedIndex];
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: LucentCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(mod.icon, size: 48, color: WhelkColors.vermilion),
              const SizedBox(height: 16),
              Text(mod.title, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(mod.subtitle, textAlign: TextAlign.center, style: WhelkTheme.mono(size: 12)),
            ],
          ),
        ),
      ),
    );
  }
}