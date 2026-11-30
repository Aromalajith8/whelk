import 'package:flutter/material.dart';
import '../../core/theme/whelk_theme.dart';
import '../../core/usb_otg_service.dart';

class DashboardScreen extends StatelessWidget {
  final UsbOtgService usbService;
  final VoidCallback onOpenCoreManager;
  final VoidCallback onOpenTerminal;

  const DashboardScreen({
    super.key,
    required this.usbService,
    required this.onOpenCoreManager,
    required this.onOpenTerminal,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: usbService,
      builder: (context, _) {
        final active = usbService.activeDevice;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            // 1. Rootless Engine Card
            LucentCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.memory_rounded, color: WhelkColors.vermilion),
                      const SizedBox(width: 10),
                      Text('Rootless Engine', style: Theme.of(context).textTheme.titleMedium),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: WhelkColors.vermilion.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: WhelkColors.vermilion.withValues(alpha: 0.4)),
                        ),
                        child: Text(
                          'NOT INSTALLED',
                          style: WhelkTheme.mono(size: 10, color: WhelkColors.vermilion, weight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Dual Engine (UML + QEMU)  •  Debian ARM64\n'
                    'Ready for Step 2: GitHub Releases manifest.',
                    style: WhelkTheme.mono(size: 12),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      FilledButton.icon(
                        onPressed: onOpenCoreManager,
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: const Text('Core Manager'),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: onOpenTerminal,
                        icon: const Icon(Icons.terminal_rounded, size: 18),
                        label: const Text('Terminal'),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // 2. USB OTG Hardware Card
            LucentCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.usb_rounded,
                        color: active != null ? WhelkColors.mint : WhelkColors.cream,
                      ),
                      const SizedBox(width: 10),
                      Text('External USB OTG', style: Theme.of(context).textTheme.titleMedium),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.refresh_rounded),
                        onPressed: usbService.refresh,
                        tooltip: 'Scan USB OTG',
                      ),
                    ],
                  ),
                  Text(usbService.status, style: WhelkTheme.mono(size: 12)),
                  if (usbService.devices.isNotEmpty) ...[
                    Divider(height: 24, color: WhelkColors.cream.withValues(alpha: 0.1)),
                    ...usbService.devices.map((d) {
                      final isBound = d.activeFd != null;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(d.displayName, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 2),
                                  Text(
                                    'VID:PID ${d.vidPid}${isBound ? '  •  FD=${d.activeFd}' : ''}',
                                    style: WhelkTheme.mono(
                                      size: 12,
                                      color: isBound ? WhelkColors.mint : WhelkColors.mutedCream,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isBound)
                              OutlinedButton(
                                onPressed: usbService.disconnect,
                                child: const Text('Release'),
                              )
                            else
                              FilledButton(
                                onPressed: () => usbService.connect(d.deviceId),
                                child: const Text('Grab FD'),
                              ),
                          ],
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}