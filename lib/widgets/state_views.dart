import 'package:flutter/material.dart';

class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 44, color: scheme.primary),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 24),
              FilledButton(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class NoConnectionView extends StatelessWidget {
  const NoConnectionView({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyStateView(
      icon: Icons.wifi_off_rounded,
      title: 'İnternet Bağlantısı Yok',
      subtitle: 'Lütfen bağlantınızı kontrol edip tekrar deneyin.',
      actionLabel: 'Tekrar Dene',
      onAction: onRetry,
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.onRetry, this.message});

  final VoidCallback onRetry;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return EmptyStateView(
      icon: Icons.error_outline_rounded,
      title: 'Bir Hata Oluştu',
      subtitle: message ?? 'İlanlar yüklenirken sorun çıktı. Lütfen tekrar deneyin.',
      actionLabel: 'Tekrar Dene',
      onAction: onRetry,
    );
  }
}

class EmptyFeedView extends StatelessWidget {
  const EmptyFeedView({super.key, required this.kategori, required this.onPost});

  final String kategori;
  final VoidCallback onPost;

  @override
  Widget build(BuildContext context) {
    return EmptyStateView(
      icon: Icons.inbox_rounded,
      title: 'Henüz İlan Yok',
      subtitle: '$kategori kategorisinde henüz ilan paylaşılmamış.\nİlk ilanı sen paylaş!',
      actionLabel: 'İlan Ver',
      onAction: onPost,
    );
  }
}
