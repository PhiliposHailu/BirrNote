import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../../core/utils/locale_provider.dart';

class BatteryOptimizationTile extends ConsumerWidget {
  const BatteryOptimizationTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.green.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(
          Icons.battery_charging_full_outlined,
          color: Colors.green,
          size: 22,
        ),
      ),
      title: Text(
        ref.watch(trProvider('background_alarms')),
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Text(ref.watch(trProvider('background_alarms_desc'))),
      trailing: const Icon(Icons.shield_outlined),
      onTap: () async {
        final isRestricted =
            await Permission.ignoreBatteryOptimizations.isDenied;

        if (!context.mounted) return;

        if (isRestricted) {
          final status = await Permission.ignoreBatteryOptimizations.request();
          if (status.isGranted && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(ref.read(trProvider('alarms_protected')))),
            );
          }
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ref.read(trProvider('alarms_already_unrestricted')),
              ),
            ),
          );
        }
      },
    );
  }
}
