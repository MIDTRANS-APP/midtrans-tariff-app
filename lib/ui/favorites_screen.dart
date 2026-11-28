import 'package:flutter/material.dart';

import '../app_state.dart';
import '../config.dart';
import 'home_button.dart';
import 'ship_request_screen.dart';
import 'theme.dart';
import 'widgets.dart';

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.s;
    return ListenableBuilder(
      listenable: app.favorites,
      builder: (context, _) {
        final rows = app.favorites.codes.where((c) => app.byCode(c) != null).toList();
        return Scaffold(
          appBar: AppBar(title: Text(s.tabFavorites), actions: const [HomeButton()]),
          body: rows.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(s.noFavorites, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, height: 1.7)),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  children: [
                    for (final code in app.favorites.codes)
                      if (app.byCode(code) case final row?)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: !AppConfig.shipRequests
                              ? RowTile(row)
                              : Row(children: [
                                  Expanded(child: RowTile(row)),
                                  IconButton(
                                    tooltip: s.shipThis,
                                    icon: const Icon(Icons.local_shipping_outlined, color: AppColors.gold),
                                    onPressed: () => openShipRequest(context, row.code, entry: 'favorites'),
                                  ),
                                ]),
                        ),
                  ],
                ),
        );
      },
    );
  }
}
