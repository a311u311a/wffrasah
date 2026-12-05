import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../constants.dart';
import '../localization/app_localizations.dart';
import '../web_widgets/web_i18n.dart';

class AboutAppScreen extends StatefulWidget {
  const AboutAppScreen({super.key});

  @override
  State<AboutAppScreen> createState() => _AboutAppScreenState();
}

class _AboutAppScreenState extends State<AboutAppScreen> {
  String _version = '';
  String get _appName => webText(context, 'وفرها صح', 'Wffrha Sah');

  @override
  void initState() {
    super.initState();
    _initPackageInfo();
  }

  Future<void> _initPackageInfo() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() {
      _version = info.version;
    });
  }

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);
    final appName = localizations?.translate('app_name') ?? _appName;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: Text(
          localizations?.translate('about_app') ?? 'About App',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: Constants.primaryColor,
            fontFamily: 'Tajawal',
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Constants.textColor),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 20),
              // Logo
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Constants.primaryColor.withValues(alpha: 0.1),
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(5),
                child: ClipOval(
                  child: Image.asset(
                    'assets/image/Rbhan.png',
                    fit: BoxFit.cover,
                    errorBuilder: (c, e, s) => Icon(Icons.shopping_bag,
                        size: 40, color: Constants.primaryColor),
                  ),
                ),
              ),
              const SizedBox(height: 15),

              Text(
                appName,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Constants.primaryColor,
                  fontFamily: 'Tajawal',
                ),
              ),
              Text(
                '${localizations?.translate('version') ?? 'Version'} $_version',
                style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[600],
                    fontFamily: 'Tajawal'),
              ),

              const SizedBox(height: 30),

              // Intro Section
              _buildSectionContainer(
                child: Column(
                  children: [
                    Text(
                      localizations?.translate('about_app_intro_title') ??
                          'Your primery destination for smart shopping and real savings.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Constants.textColor,
                          fontFamily: 'Tajawal'),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _t(
                        localizations,
                        'about_app_intro_body',
                        'في وفرها صح، نؤمن بأن التسوق الممتع لا ينبغي أن يكون باهظ الثمن...',
                      ),
                      textAlign: TextAlign.justify,
                      style: const TextStyle(
                          fontSize: 14,
                          height: 1.6,
                          color: Constants.textColor,
                          fontFamily: 'Tajawal'),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Why Us Section
              _buildSectionContainer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Text(
                        localizations?.translate('why_us_title') ??
                            'Why Us? (What makes us special?)',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Constants.primaryColor,
                            fontFamily: 'Tajawal'),
                      ),
                    ),
                    const SizedBox(height: 15),
                    Text(
                      _t(
                        localizations,
                        'why_us_intro',
                        'Because we ensure you get a discount code that works from the first time...',
                      ),
                      textAlign: TextAlign.justify,
                      style: const TextStyle(
                          fontSize: 14, height: 1.5, fontFamily: 'Tajawal'),
                    ),
                    const SizedBox(height: 10),
                    _buildFeatureItem(
                        localizations
                                ?.translate('feature_daily_update_title') ??
                            'Daily Update',
                        localizations?.translate('feature_daily_update_desc') ??
                            'We manually check and test all coupons daily...'),
                    _buildFeatureItem(
                        localizations
                                ?.translate('feature_exclusive_offers_title') ??
                            'Exclusive Offers',
                        _t(
                          localizations,
                          'feature_exclusive_offers_desc',
                          'Special discount codes for wffrhasah users only...',
                        )),
                    _buildFeatureItem(
                        localizations
                                ?.translate('feature_smart_alerts_title') ??
                            'Smart Alerts',
                        localizations?.translate('feature_smart_alerts_desc') ??
                            'Never miss a chance! We will send you instant notifications...'),
                    _buildFeatureItem(
                        localizations
                                ?.translate('feature_transparency_title') ??
                            'Total Transparency',
                        localizations?.translate('feature_transparency_desc') ??
                            'Clarifying all coupon usage conditions clearly before use.'),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Social Media Section
              _buildSectionContainer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      localizations?.translate('follow_us_text') ??
                          'Follow us and share your experience...',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 14, height: 1.5, fontFamily: 'Tajawal'),
                    ),
                    const SizedBox(height: 15),
                    _buildSocialRow(
                        'assets/icon/x.png',
                        localizations?.translate('x_platform') ??
                            'X (تويتر سابقاً)',
                        '@wffrhasah',
                        'https://x.com/wffrhasah'),
                    _buildSocialRow(
                        'assets/icon/instagram.png',
                        localizations?.translate('instagram_platform') ??
                            'إنستغرام',
                        '@wffrhasah',
                        'https://www.instagram.com/wffrhasah'),
                    _buildSocialRow(
                        'assets/icon/tiktok.png',
                        localizations?.translate('tiktok_platform') ??
                            'تيك توك',
                        '@wffrhasah',
                        'https://www.tiktok.com/@wffrhasah'),
                  ],
                ),
              ),

              const SizedBox(height: 20),
              _buildSectionContainer(
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    '79c9',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey[600],
                      fontFamily: 'Tajawal',
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 30),
              Text(
                '© ${DateTime.now().year} ${localizations?.translate('rights_reserved_Wffrasah') ?? "جميع الحقوق محفوظة لتطبيق وموقع وفرها صح"}',
                style: TextStyle(
                    fontSize: 10,
                    color: Colors.grey[400],
                    fontFamily: 'Tajawal'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _t(
    AppLocalizations? localizations,
    String key,
    String fallback,
  ) {
    return (localizations?.translate(key) ?? fallback).replaceAll(
      '{appName}',
      localizations?.translate('app_name') ?? _appName,
    );
  }

  Widget _buildSectionContainer({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05), blurRadius: 10),
        ],
      ),
      child: child,
    );
  }

  Widget _buildFeatureItem(String title, String desc) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle, color: Colors.green, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: const TextStyle(
                    color: Constants.textColor,
                    fontFamily: 'Tajawal',
                    height: 1.5),
                children: [
                  TextSpan(
                      text: '$title: ',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  TextSpan(text: desc, style: const TextStyle(fontSize: 13)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSocialRow(
      String iconPath, String platform, String handle, String url) {
    return InkWell(
      onTap: () async {
        final uri = Uri.parse(url);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      },
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // عرض أيقونة الصورة إذا كانت متوفرة، وإلا عرض أيقونة رابط
            SizedBox(
                width: 24,
                height: 24,
                child: Image.asset(iconPath,
                    errorBuilder: (context, error, stackTrace) =>
                        Icon(Icons.link, color: Colors.grey[400], size: 20))),
            const SizedBox(width: 10),
            Text('$platform: ',
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontFamily: 'Tajawal')),
            Text(handle,
                style: const TextStyle(
                    color: Colors.blue,
                    fontFamily: 'Tajawal',
                    decoration: TextDecoration.underline,
                    decorationColor: Colors.blue)),
          ],
        ),
      ),
    );
  }
}
