import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../features/auth/data/auth_models.dart';
import '../../features/auth/providers/auth_controller.dart';
import '../router/app_routes.dart';
import '../strings/app_strings.dart';
import '../theme/theme.dart';

class _AvatarDiskCache {
  static final Map<String, Uint8List> _memoryCache = <String, Uint8List>{};

  static String _cacheFileName(String url) {
    final encoded = base64Url.encode(utf8.encode(url)).replaceAll('=', '');
    final suffix = encoded.length > 40
        ? encoded.substring(encoded.length - 40)
        : encoded;
    return 'profile_avatar_$suffix.img';
  }

  static Future<File?> _resolveFile(String url) async {
    try {
      final directory = await getApplicationSupportDirectory();
      return File('${directory.path}/${_cacheFileName(url)}');
    } on Object {
      return null;
    }
  }

  static Future<Uint8List?> read(String url) async {
    final inMemory = _memoryCache[url];
    if (inMemory != null) {
      return inMemory;
    }
    final file = await _resolveFile(url);
    if (file == null || !await file.exists()) {
      return null;
    }
    try {
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        return null;
      }
      _memoryCache[url] = bytes;
      return bytes;
    } on Object {
      return null;
    }
  }

  static Future<Uint8List?> fetchAndStore(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    final client = HttpClient();
    try {
      final request = await client.getUrl(uri);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
        if (builder.length > 2 * 1024 * 1024) {
          return null;
        }
      }
      final bytes = builder.takeBytes();
      if (bytes.isEmpty) {
        return null;
      }
      _memoryCache[url] = bytes;
      final file = await _resolveFile(url);
      if (file != null) {
        await file.writeAsBytes(bytes, flush: true);
      }
      return bytes;
    } on Object {
      return null;
    } finally {
      client.close(force: false);
    }
  }
}

class NotProfileAvatar extends StatefulWidget {
  const NotProfileAvatar({super.key, this.imageUrl, this.name, this.size = 36});

  final String? imageUrl;
  final String? name;
  final double size;

  @override
  State<NotProfileAvatar> createState() => _NotProfileAvatarState();
}

class _NotProfileAvatarState extends State<NotProfileAvatar> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _loadAvatar();
  }

  @override
  void didUpdateWidget(covariant NotProfileAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _bytes = null;
      _loadAvatar();
    }
  }

  void _loadAvatar() {
    final url = widget.imageUrl?.trim();
    if (url == null || url.isEmpty) {
      return;
    }
    unawaited(_loadFromCacheThenNetwork(url));
  }

  Future<void> _loadFromCacheThenNetwork(String url) async {
    final cached = await _AvatarDiskCache.read(url);
    if (cached != null && mounted && widget.imageUrl?.trim() == url) {
      setState(() => _bytes = cached);
    }
    final fetched = await _AvatarDiskCache.fetchAndStore(url);
    if (fetched != null && mounted && widget.imageUrl?.trim() == url) {
      setState(() => _bytes = fetched);
    }
  }

  String? _initial() {
    final trimmed = widget.name?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed.substring(0, 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textTheme = context.textTheme;
    final initial = _initial();
    final bytes = _bytes;

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: ClipOval(
        child: ColoredBox(
          color: scheme.surfaceContainerHighest,
          child: bytes != null
              ? Image.memory(
                  bytes,
                  width: widget.size,
                  height: widget.size,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      _buildFallback(scheme, textTheme, initial),
                )
              : _buildFallback(scheme, textTheme, initial),
        ),
      ),
    );
  }

  Widget _buildFallback(
    ColorScheme scheme,
    TextTheme textTheme,
    String? initial,
  ) {
    if (initial != null) {
      return Center(
        child: Text(
          initial,
          style: textTheme.labelLarge?.copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }
    return Center(
      child: Icon(
        LucideIcons.user,
        size: widget.size * 0.5,
        color: scheme.onSurfaceVariant,
      ),
    );
  }
}

class NotProfileAvatarButton extends ConsumerWidget {
  const NotProfileAvatarButton({super.key, this.size = 34});

  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider).value;
    final user = authState is AuthenticatedState ? authState.user : null;

    return Semantics(
      button: true,
      label: AppStrings.settingsTitle,
      excludeSemantics: true,
      child: InkResponse(
        radius: NotSizes.minTouchTarget / 2,
        onTap: () {
          GoRouter.maybeOf(context)?.push(AppRoutes.settings);
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: NotSizes.minTouchTarget,
            minHeight: NotSizes.minTouchTarget,
          ),
          child: Center(
            child: NotProfileAvatar(
              imageUrl: user?.image,
              name: user?.name,
              size: size,
            ),
          ),
        ),
      ),
    );
  }
}
