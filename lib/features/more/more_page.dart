import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/session_store.dart';
import '../../theme/tokens.dart';

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final session = context.watch<SessionStore>();
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Text(
            'Más',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            value: store.themeMode == ThemeMode.dark,
            onChanged: (_) => store.toggleTheme(),
            title: const Text('Modo oscuro'),
            subtitle: Text(
              store.themeMode == ThemeMode.dark ? 'Activado' : 'Desactivado',
            ),
            activeTrackColor: AppColors.terracotta,
          ),
          ListTile(
            leading: Badge(
              isLabelVisible: store.pendingCatalogRequests.isNotEmpty,
              label: Text('${store.pendingCatalogRequests.length}'),
              backgroundColor: AppColors.terracotta,
              child: const Icon(Icons.notifications_outlined),
            ),
            title: const Text('Notificaciones'),
            subtitle: const Text('Pedidos del catálogo para aprobar'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/notificaciones'),
          ),
          ListTile(
            leading: const Icon(Icons.people_alt_outlined),
            title: const Text('Clientes'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/clientes'),
          ),
          if (session.canViewTeam)
            ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: const Text('Equipo'),
              subtitle: Text(session.company?.name ?? ''),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/equipo'),
            ),
          if (session.canManageLots)
            ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: const Text('Lotes'),
              subtitle: const Text('Costo de la ropa por lote'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/lotes'),
            ),
          if (session.canManageLots)
            ListTile(
              leading: const Icon(Icons.local_shipping_outlined),
              title: const Text('Transportes'),
              subtitle: const Text('Gastos de envío repartidos en los lotes'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/transportes'),
            ),
          if (session.canViewBusinessStats)
            ListTile(
              leading: const Icon(Icons.bar_chart_outlined),
              title: const Text('Estadísticas'),
              subtitle: const Text('Prendas en stock y ventas de la app'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/estadisticas'),
            ),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Configuración'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/config'),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Cerrar sesión'),
            subtitle: Text(session.user?.email ?? ''),
            onTap: session.isBusy ? null : session.signOut,
          ),
        ],
      ),
    );
  }
}
