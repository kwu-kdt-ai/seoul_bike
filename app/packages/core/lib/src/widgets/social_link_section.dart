import 'package:material_ui/material_ui.dart';

import '../api/api_exception.dart';
import '../api/auth_api.dart';
import '../auth/social_sign_in.dart';
import '../theme/tokens.dart';
import 'buttons.dart';
import 'text_field.dart';

/// 로그인된 계정에 카카오, 구글 계정 연결 (기사는 연결해야 소셜 로그인 가능, #90)
/// 지금은 기사 앱 임시 홈에 있음 / 설정 화면이 생기면 그쪽으로 옮기기
class SbSocialLinkSection extends StatefulWidget {
  const SbSocialLinkSection({super.key, required this.authApi, required this.socialSignIn});

  final AuthApi authApi;
  final SbSocialSignIn socialSignIn;

  @override
  State<SbSocialLinkSection> createState() => _SbSocialLinkSectionState();
}

class _SbSocialLinkSectionState extends State<SbSocialLinkSection> {
  List<SocialLink>? _links;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final links = await widget.authApi.socialLinks();
      if (!mounted) return;
      setState(() {
        _links = links;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _link(SbSocialProvider provider) async {
    if (_busy) return;
    _busy = true;
    try {
      final credential = await widget.socialSignIn.signIn(provider);
      if (credential == null) return; // 취소
      await widget.authApi.linkSocial(provider: provider.apiName, idToken: credential.idToken, nonce: credential.nonce);
      if (!mounted) return;
      showSbNotice(context, '${provider.label} 계정을 연결했어요. 다음부터 ${provider.label}로 로그인할 수 있어요.');
      await _load();
    } on SbSocialSignInException catch (e) {
      if (mounted) showSbNotice(context, e.message);
    } on ApiException catch (e) {
      // 서버 문구 그대로 (이미 다른 계정에 연결된 소셜 계정 등)
      if (mounted) showSbNotice(context, e.message);
    } finally {
      _busy = false;
    }
  }

  SocialLink? _linked(SbSocialProvider provider) {
    for (final link in _links ?? const <SocialLink>[]) {
      if (link.provider == provider.apiName) return link;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('소셜 계정 연결', style: SbText.sectionTitle),
        const SizedBox(height: SbSpace.xs),
        Text('연결하면 다음부터 사번 대신 카카오나 구글로 로그인할 수 있어요.', style: SbText.caption),
        const SizedBox(height: SbSpace.m),
        if (_error != null) ...[
          Text(_error!, style: SbText.caption.copyWith(color: SbColors.danger)),
          const SizedBox(height: SbSpace.m),
        ],
        for (final provider in SbSocialProvider.values) ...[
          _row(provider),
          const SizedBox(height: SbSpace.m),
        ],
      ],
    );
  }

  Widget _row(SbSocialProvider provider) {
    final link = _linked(provider);
    if (link != null) {
      final email = link.email == null ? '' : ' (${link.email})';
      return Text('${provider.label} 연결됨$email', style: SbText.bodySmall);
    }
    final onPressed = _links == null ? null : () => _link(provider);
    return switch (provider) {
      SbSocialProvider.kakao => SbKakaoButton(onPressed: onPressed),
      SbSocialProvider.google => SbGoogleButton(onPressed: onPressed),
    };
  }
}
