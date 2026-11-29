import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../config.dart';
import 'mira_screen.dart';
import 'motion.dart';
import 'ship_request_screen.dart';
import 'theme.dart';

void _expert(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MiraScreen(standalone: true, askTeam: true)));

/// «تواصل معنا» in About (owner 2026-11-29): a quote, an expert, WhatsApp, email.
class ContactUsCard extends StatelessWidget {
  const ContactUsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context).s;
    return Container(
      key: const ValueKey('contact-us'),
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.gold),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.contactTitle, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(s.contactLine, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 12),
          if (AppConfig.shipRequests) ...[
            Pressable(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.gold, foregroundColor: AppColors.ground, minimumSize: const Size.fromHeight(46)),
                icon: const Icon(Icons.local_shipping_outlined, size: 20),
                label: Text(s.requestQuote, style: const TextStyle(fontWeight: FontWeight.w700)),
                onPressed: () => openShipRequest(context, null, entry: 'about'),
              ),
            ),
            const SizedBox(height: 8),
          ],
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.goldText,
              side: const BorderSide(color: AppColors.gold),
              minimumSize: const Size.fromHeight(44),
            ),
            icon: const Icon(Icons.support_agent, size: 20),
            label: Text(s.miraTeam),
            onPressed: () => _expert(context),
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.spaceEvenly,
            children: [
              TextButton.icon(
                icon: const Icon(Icons.chat, color: AppColors.gold, size: 18),
                label: Text(s.whatsapp, style: const TextStyle(color: AppColors.goldText)),
                onPressed: () => launchUrl(Uri.parse(AppConfig.whatsappUrl), mode: LaunchMode.externalApplication),
              ),
              TextButton.icon(
                icon: const Icon(Icons.mail_outline, color: AppColors.gold, size: 18),
                label: const Text(
                  AppConfig.contactEmail,
                  textDirection: TextDirection.ltr,
                  softWrap: false,
                  style: TextStyle(color: AppColors.goldText),
                ),
                onPressed: () => launchUrl(Uri(scheme: 'mailto', path: AppConfig.contactEmail)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Under «not found» and «no results»: the moment a visitor does not know the code.
class ExpertHelp extends StatelessWidget {
  const ExpertHelp({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context).s;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.notFoundHelp, style: const TextStyle(fontSize: 13, height: 1.6)),
          const SizedBox(height: 6),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Pressable(
              child: OutlinedButton.icon(
                key: const ValueKey('expert-help'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.goldText,
                  side: const BorderSide(color: AppColors.gold),
                ),
                icon: const Icon(Icons.support_agent, size: 18),
                label: Text(s.classifyMine),
                onPressed: () => _expert(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
