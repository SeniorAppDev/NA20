import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../core/theme/app_colors.dart';
import '../services/the_sports_db_service.dart';

// HTTP headers for image requests - ESPN CDN may block requests without proper User-Agent
const Map<String, String> _imageHttpHeaders = {
  'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1',
  'Accept': 'image/webp,image/apng,image/*,*/*;q=0.8',
};

class CachedImage extends StatelessWidget {
  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? placeholder;
  final Widget? errorWidget;
  final BorderRadius? borderRadius;

  const CachedImage({
    super.key,
    this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorWidget,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    if (url == null || url!.isEmpty) {
      return _buildPlaceholder();
    }

    Widget image = CachedNetworkImage(
      imageUrl: url!,
      width: width,
      height: height,
      fit: fit,
      httpHeaders: _imageHttpHeaders,
      placeholder: (context, url) => placeholder ?? _buildPlaceholder(),
      errorWidget: (context, url, error) => errorWidget ?? _buildPlaceholder(),
    );

    if (borderRadius != null) {
      image = ClipRRect(
        borderRadius: borderRadius!,
        child: image,
      );
    }

    return image;
  }

  Widget _buildPlaceholder() {
    // Calculate safe icon size - avoid infinite values
    final iconSize = (width != null && width!.isFinite) ? width! * 0.5 : 20.0;

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.textTertiary.withValues(alpha: 0.3),
        borderRadius: borderRadius,
      ),
      child: Center(
        child: Icon(
          Icons.image_outlined,
          color: AppColors.textSecondary,
          size: iconSize.clamp(16.0, 48.0),
        ),
      ),
    );
  }
}

class TeamLogo extends StatelessWidget {
  final String? url;
  final double size;

  const TeamLogo({
    super.key,
    this.url,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    return CachedImage(
      url: url,
      width: size,
      height: size,
      fit: BoxFit.contain,
      placeholder: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.textTertiary.withValues(alpha: 0.3),
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.shield_outlined,
          color: AppColors.textSecondary,
          size: size * 0.5,
        ),
      ),
      errorWidget: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.textTertiary.withValues(alpha: 0.3),
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.shield_outlined,
          color: AppColors.textSecondary,
          size: size * 0.5,
        ),
      ),
    );
  }
}

class PlayerPhoto extends StatefulWidget {
  final String? url;
  final String? playerName;
  final double size;

  const PlayerPhoto({
    super.key,
    this.url,
    this.playerName,
    this.size = 50,
  });

  @override
  State<PlayerPhoto> createState() => _PlayerPhotoState();
}

class _PlayerPhotoState extends State<PlayerPhoto> {
  String? _resolvedURL;
  bool _didResolve = false;
  bool _primaryFailed = false;

  @override
  void initState() {
    super.initState();
    _resolvePhoto();
  }

  @override
  void didUpdateWidget(PlayerPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.playerName != widget.playerName) {
      _didResolve = false;
      _primaryFailed = false;
      _resolvePhoto();
    }
  }

  Future<void> _resolvePhoto() async {
    if (_didResolve) return;

    // Step 1: Try primary URL (ESPN headshot)
    if (widget.url != null && widget.url!.isNotEmpty) {
      setState(() {
        _resolvedURL = widget.url;
        _didResolve = true;
      });
      return;
    }

    // Step 2: Try TheSportsDB search by player name
    if (widget.playerName != null && widget.playerName!.isNotEmpty) {
      final images = await TheSportsDBService.instance.getPlayerImages(widget.playerName!);
      if (mounted && images?.bestURL != null) {
        setState(() {
          _resolvedURL = images!.bestURL;
          _didResolve = true;
        });
        return;
      }
    }

    // Step 3: No image available
    if (mounted) {
      setState(() => _didResolve = true);
    }
  }

  void _onImageError() {
    if (!_primaryFailed && widget.playerName != null && widget.playerName!.isNotEmpty) {
      _primaryFailed = true;
      // Try TheSportsDB fallback
      TheSportsDBService.instance.getPlayerImages(widget.playerName!).then((images) {
        if (mounted && images?.bestURL != null) {
          setState(() => _resolvedURL = images!.bestURL);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: _resolvedURL != null && _resolvedURL!.isNotEmpty
          ? CachedNetworkImage(
              imageUrl: _resolvedURL!,
              width: widget.size,
              height: widget.size,
              fit: BoxFit.cover,
              httpHeaders: _imageHttpHeaders,
              placeholder: (_, __) => _buildSilhouette(),
              errorWidget: (_, __, ___) {
                _onImageError();
                return _buildSilhouette();
              },
            )
          : _buildSilhouette(),
    );
  }

  Widget _buildSilhouette() {
    // Custom silhouette matching Swift style
    return Container(
      width: widget.size,
      height: widget.size,
      decoration: const BoxDecoration(
        color: Color(0xFF2A2A2A),
        shape: BoxShape.circle,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Head
          Positioned(
            top: widget.size * 0.18,
            child: Container(
              width: widget.size * 0.33,
              height: widget.size * 0.33,
              decoration: const BoxDecoration(
                color: Color(0xFF555555),
                shape: BoxShape.circle,
              ),
            ),
          ),
          // Shoulders
          Positioned(
            bottom: widget.size * 0.08,
            child: Container(
              width: widget.size * 0.6,
              height: widget.size * 0.35,
              decoration: BoxDecoration(
                color: const Color(0xFF555555),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(widget.size * 0.3),
                  topRight: Radius.circular(widget.size * 0.3),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
