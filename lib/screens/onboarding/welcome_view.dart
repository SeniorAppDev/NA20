import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../core/theme/app_colors.dart';
import '../../services/localizer.dart';
import '../../widgets/web_view_sheet.dart';

class WelcomeView extends StatefulWidget {
  final VoidCallback onContinue;

  const WelcomeView({super.key, required this.onContinue});

  @override
  State<WelcomeView> createState() => _WelcomeViewState();
}

class _WelcomeViewState extends State<WelcomeView> {
  VideoPlayerController? _videoController;
  bool _isVideoInitialized = false;

  @override
  void initState() {
    super.initState();
    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    try {
      _videoController = VideoPlayerController.asset('assets/videos/onboarding_bg_video.mp4');
      await _videoController!.initialize();
      if (!mounted) return;
      _videoController!.setLooping(true);
      _videoController!.setVolume(0);
      await _videoController!.play();
      if (mounted) {
        setState(() => _isVideoInitialized = true);
      }
    } catch (e) {
      // Video failed to load - this can happen after hot reload
      // Try to dispose and recreate
      debugPrint('Video init error: $e');
      _videoController?.dispose();
      _videoController = null;
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  void _openPrivacyPolicy() {
    showWebViewSheet(context, 'Privacy Policy', 'https://betrepublicapp.com/privacy-policy/');
  }

  void _openTerms() {
    showWebViewSheet(context, 'Terms of Service', 'https://betrepublicapp.com/terms-conditions/');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Video background or fallback color
          if (_isVideoInitialized && _videoController != null)
            SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: _videoController!.value.size.width,
                  height: _videoController!.value.size.height,
                  child: VideoPlayer(_videoController!),
                ),
              ),
            )
          else
            Container(color: AppColors.navyDark),

          // Dark overlay gradient
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.navyDark.withValues(alpha: 0.3),
                  AppColors.black.withValues(alpha: 0.5),
                  AppColors.black.withValues(alpha: 0.85),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),

          // Content - no SafeArea on top, gradient flows edge-to-edge
          Padding(
            padding: EdgeInsets.only(
              left: 24,
              right: 24,
              bottom: 60,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Spacer(),

                // Title
                Text(
                  Localizer.instance.t('onboarding.welcome_title'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 36,
                    fontWeight: FontWeight.bold,
                    height: 1.15,
                  ),
                ),

                const SizedBox(height: 8),

                // Subtitle
                Text(
                  Localizer.instance.t('onboarding.welcome_sub'),
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),

                const SizedBox(height: 24),

                // Start button
                SizedBox(
                  width: double.infinity,
                  child: GestureDetector(
                    onTap: () {
                      _videoController?.pause();
                      widget.onContinue();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.8),
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        Localizer.instance.t('onboarding.start'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Privacy Policy and Terms text
                Wrap(
                  children: [
                    Text(
                      Localizer.instance.t('onboarding.accept_prefix'),
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    GestureDetector(
                      onTap: _openPrivacyPolicy,
                      child: Text(
                        Localizer.instance.t('onboarding.privacy'),
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 12,
                          decoration: TextDecoration.underline,
                          decorationColor: AppColors.primary,
                        ),
                      ),
                    ),
                    Text(
                      Localizer.instance.t('onboarding.and'),
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    GestureDetector(
                      onTap: _openTerms,
                      child: Text(
                        Localizer.instance.t('onboarding.terms'),
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 12,
                          decoration: TextDecoration.underline,
                          decorationColor: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
