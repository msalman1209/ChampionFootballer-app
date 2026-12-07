import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Static pages — mirrors the website (web: src/app/about/page.tsx,
/// src/app/contact/page.tsx, src/app/privacy/page.tsx,
/// src/app/terms/page.tsx).
///
/// Each page first tries its public CMS endpoint
/// (GET /api/static-content/{key}) and falls back to the website's own
/// copy when the CMS has nothing. The contact form posts to
/// POST /api/contact { name, email, message }.

class _Section {
  const _Section(this.heading, this.body);

  final String heading;
  final String body;
}

Future<Map<String, String>?> _fetchCms(
    ApiClient api, String key) async {
  try {
    final data = await api.get('/api/static-content/$key');
    final map = data is Map<String, dynamic> ? data : <String, dynamic>{};
    final item = map['data'] is Map
        ? Map<String, dynamic>.from(map['data'] as Map)
        : map;
    final title = (item['title'] ?? '').toString();
    final content = (item['content'] ?? '').toString();
    if (title.isEmpty && content.isEmpty) return null;
    return {'title': title, 'content': content};
  } catch (_) {
    return null;
  }
}

class _StaticScaffold extends StatelessWidget {
  const _StaticScaffold({
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title.toUpperCase())),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        child: child,
      ),
    );
  }
}

Widget _heading(String text) {
  return Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
    child: Text(
      text.toUpperCase(),
      style: AppText.sectionTitle.copyWith(fontSize: 15),
    ),
  );
}

Widget _paragraph(String text) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(text, style: AppText.dim.copyWith(height: 1.5)),
  );
}

// ---------------------------------------------------------------- About ---

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  bool _loading = true;
  Map<String, String>? _cms;

  @override
  void initState() {
    super.initState();
    _fetchCms(context.read<ApiClient>(), 'about_cf').then((value) {
      if (mounted) {
        setState(() {
          _cms = value;
          _loading = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = _cms?['title'] ?? 'About CF';
    final content = _cms?['content'];
    return _StaticScaffold(
      title: title,
      child: _loading
          ? const LoadingView(message: 'Loading...')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (content != null && content.isNotEmpty)
                  Text(content, style: AppText.dim.copyWith(height: 1.5))
                else ...[
                  _paragraph(
                      'Welcome to Champion Footballer, where football, competition and bragging rights come together. Every match counts, every performance matters and every player has the opportunity to make their mark.'),
                  _paragraph(
                      'Whether you\'re playing for fun, competing with friends, taking on rivals or chasing the top spot, this is your game. Make your contribution, deliver winning performances, earn XP and climb the rankings. Whatever your position, ability or experience, there\'s always something to play for.'),
                  _heading('Our journey: from 2015 to a new era of football.'),
                  _paragraph(
                      'Our journey began in 2015 with a vision to bring grassroots football and competition together. Following the launch of our first web app in 2022, Champion Footballer now enters its next chapter with a dedicated mobile app, bringing the entire experience straight to your fingertips.'),
                  _heading('Your game. Your stats. Your legacy.'),
                  _paragraph(
                      'Create your player profile, organise matches with ease, build your squads and bring your competitions to life. Track your appearances, wins, performances and individual statistics. Earn XP, unlock achievements and climb the rankings. Celebrate your success in your very own Trophy Room, where every match adds another chapter to your football story.'),
                  _heading('Don\'t just play the game. Own your ranking.'),
                  _paragraph(
                      'Every performance is an opportunity to rise. Compete in league tables, challenge your rivals and fight for the number one spot. With player rankings, match history, virtual awards and our unique Match Win Contribution Index, we recognise more than just goals and assists. Every tackle, save, pass, interception and contribution can make a difference.'),
                  _paragraph(
                      'Earn Player of the Match, collect achievements, build your reputation and give your rivals something to chase. From your first XP milestone to the top of the leaderboard, there\'s always another challenge to take on and another achievement to unlock.'),
                  _heading('Every player has a story. Every match builds a legacy.'),
                  _paragraph(
                      'Champion Footballer brings together the passion of grassroots football, the excitement of competition and the spirit of playing with friends.'),
                  _paragraph(
                      'It\'s where casual kickabouts become competitions, friendships become rivalries and every player gets the opportunity to be recognised.'),
                  _paragraph('Your matches. Your achievements. Your rankings. Your legacy.'),
                  _paragraph(
                      'The final whistle might end the match. The competition never stops.'),
                ],
              ],
            ),
    );
  }
}

// -------------------------------------------------------------- Contact ---

class ContactScreen extends StatefulWidget {
  const ContactScreen({super.key});

  @override
  State<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<ContactScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _message = TextEditingController();
  bool _loading = true;
  bool _sending = false;
  String _subtitle =
      'Have a question or feedback? Fill out the form below and we\'ll get back to you!';

  @override
  void initState() {
    super.initState();
    _fetchCms(context.read<ApiClient>(), 'contact_details').then((value) {
      if (mounted) {
        setState(() {
          if (value != null && value['content']!.isNotEmpty) {
            _subtitle = value['content']!;
          }
          _loading = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final name = _name.text.trim();
    final email = _email.text.trim();
    final message = _message.text.trim();
    if (name.length < 3) {
      _snack('Name must be at least 3 characters');
      return;
    }
    if (name.length > 41) {
      _snack('Name must be 41 characters or less');
      return;
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _snack('Please enter a valid email address');
      return;
    }
    if (message.isEmpty) {
      _snack('Please write a message');
      return;
    }
    setState(() => _sending = true);
    try {
      await context.read<ApiClient>().post('/api/contact', body: {
        'name': name,
        'email': email,
        'message': message,
      });
      if (!mounted) return;
      _name.clear();
      _email.clear();
      _message.clear();
      _snack('Message sent successfully');
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } catch (e) {
      if (mounted) _snack('Failed to send message');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('CONTACT US')),
      body: _loading
          ? const LoadingView(message: 'Loading...')
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _subtitle,
                    textAlign: TextAlign.center,
                    style: AppText.dim.copyWith(height: 1.5),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Your name',
                      hintText: 'Name',
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Your email',
                      hintText: 'Email',
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _message,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      labelText: 'Your message',
                      hintText: 'Write your message...',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _sending ? null : _send,
                    child: _sending
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('SEND MESSAGE'),
                  ),
                ],
              ),
            ),
    );
  }
}

// -------------------------------------------------------------- Privacy ---

const List<_Section> _kPrivacySections = [
  _Section('Purpose of this Privacy Policy',
      'This notice explains what information we collect about you, how we use it, and the rights you have over your personal data when you use Champion Footballer.'),
  _Section('Summary of Key Points',
      'This summary provides key points from our privacy notice. You can find more details about any of these topics below or by using the table of contents to find the section you are looking for.'),
  _Section('Table of Contents',
      'Use the sections below to jump to the topic you need: what we collect, how we process it, who we share it with, cookies, social logins, international transfers, retention, minors, and your rights.'),
  _Section('What Information Do We Collect?',
      'We collect personal information you provide to us — such as your name, email address and profile details when you register — as well as information collected automatically when you use the app, such as usage data.'),
  _Section('How Do We Process Your Information?',
      'We process your information to provide and improve the service, manage your account, run leagues and matches, calculate XP and rankings, and communicate with you.'),
  _Section(
      'When and With Whom Do We Share Your Personal Information?',
      'In short: we may share information in specific situations described in this section and/or with the following third parties, for example service providers who help us operate the platform.'),
  _Section('Do We Use Cookies and Other Tracking Technologies?',
      'We may use cookies and similar tracking technologies to keep you signed in, remember your preferences, and understand how the service is used.'),
  _Section('How Do We Handle Your Social Logins?',
      'If you sign in with a social account such as Google, Facebook or Apple, we receive the profile information that provider shares with us in line with your settings there.'),
  _Section('Is Your Information Transferred Internationally?',
      'Your information may be transferred to, stored, and processed in countries other than your own, where our servers or service providers are located.'),
  _Section('How Long Do We Keep Your Information?',
      'We keep your personal information only for as long as needed for the purposes described in this notice, unless a longer retention period is required by law.'),
  _Section('Do We Collect Information From Minors?',
      'We do not knowingly collect personal information from children under the applicable age without appropriate consent. If you believe a minor has provided information, please contact us so we can remove it.'),
  _Section('What Are Your Privacy Rights?',
      'Depending on where you live, you may have the right to access, correct, or delete your personal information. Withdrawing your consent: if we rely on your consent to process your personal information, you can withdraw it at any time by contacting us using the contact details in the section below.'),
  _Section('Controls for Do-Not-Track Features',
      'Most browsers have a Do-Not-Track setting. We do not currently respond to Do-Not-Track signals because there is no consistent industry standard for doing so.'),
  _Section('Do California Residents Have Specific Privacy Rights?',
      'California residents may have additional rights under California law, including the right to know what personal information is collected and to request its deletion.'),
  _Section('Do We Make Updates to This Notice?',
      'We may update this notice from time to time. The updated version will be indicated by a revised date, and we encourage you to review it regularly.'),
  _Section('How Can You Contact Us About This Notice?',
      'If you have questions or comments about this notice, you can contact us through the Contact Us page in the app.'),
];

class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  bool _loading = true;
  Map<String, String>? _cms;

  @override
  void initState() {
    super.initState();
    _fetchCms(context.read<ApiClient>(), 'privacy_policy').then((value) {
      if (mounted) {
        setState(() {
          _cms = value;
          _loading = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = _cms?['title'] ?? 'Privacy Policy';
    final content = _cms?['content'];
    return _StaticScaffold(
      title: title,
      child: _loading
          ? const LoadingView(message: 'Loading...')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (content != null && content.isNotEmpty)
                  Text(content, style: AppText.dim.copyWith(height: 1.5))
                else
                  ..._kPrivacySections.expand((s) => [
                        _heading(s.heading),
                        _paragraph(s.body),
                      ]),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------- Terms ---

const List<_Section> _kTermsSections = [
  _Section('Agreement to Terms',
      'By using Champion Footballer you agree to these Terms & Conditions. If you do not agree, please do not use the service.'),
  _Section('Intellectual Property Rights',
      'The site, app and all content — including text, graphics, logos and software — are owned by us or licensed to us and protected by intellectual property laws.'),
  _Section('User Representations',
      'By registering you represent that the information you provide is true and accurate, that you are legally able to agree to these terms, and that you will use the service lawfully.'),
  _Section('User Registration',
      'You must keep your account details accurate and your password confidential. You are responsible for all activity under your account.'),
  _Section('Prohibited Activities',
      'You must not misuse the service, including systematically retrieving data to build a competing database, harassing other players, cheating, or interfering with the platform, without written permission from us.'),
  _Section('User Generated Contributions',
      'The site may invite you to chat, contribute, or participate in blogs, message boards, online forums and other functionality. Contributions you post may be viewable by other users and through third-party websites, and are treated as non-confidential.'),
  _Section('Contribution License',
      'By posting contributions you grant us a licence to use, reproduce and display them in connection with operating and promoting the service.'),
  _Section('Mobile Application License',
      'We grant you a limited, non-transferable licence to use the mobile app on a device you own or control, in line with these terms and the app store rules.'),
  _Section('Submissions',
      'Any feedback or suggestions you send us may be used freely by us without obligation to you.'),
  _Section('Advertisers',
      'The service may include advertising. We are not responsible for the content or practices of advertisers.'),
  _Section('Site Management',
      'We may manage the site and service, including monitoring use, taking action against misuse, and changing or removing content at our discretion.'),
  _Section('Privacy Policy',
      'Your use of the service is also governed by our Privacy Policy, which explains how we collect and use your information.'),
  _Section('Term and Termination',
      'These terms apply while you use the service. We may suspend or terminate your access if you breach them.'),
  _Section('Modifications and Interruptions',
      'We may modify, suspend or interrupt the service at any time, with or without notice, for maintenance or other reasons.'),
  _Section('Governing Law',
      'These terms are governed by the laws of the jurisdiction in which the service operates.'),
  _Section('Dispute Resolution',
      'Disputes should first be raised with us directly. If they cannot be resolved informally, they will be handled as described in this section.'),
  _Section('Corrections',
      'Information on the service may contain errors. We may correct errors or change content at any time without notice.'),
  _Section('Disclaimer',
      'The service is provided "as is" and "as available". We make no warranties beyond those required by law.'),
  _Section('Limitations of Liability',
      'To the extent permitted by law, we are not liable for indirect or consequential losses arising from your use of the service.'),
  _Section('Indemnification',
      'You agree to indemnify us against claims arising from your use of the service or breach of these terms.'),
  _Section('User Data',
      'We may store data relating to your use of the service, including match records and statistics, to operate the platform.'),
  _Section('Electronic Communications, Transactions, and Signatures',
      'By using the service you consent to receive electronic communications, and agree that electronic signatures and records are valid.'),
  _Section('California Users and Residents',
      'California users may have additional rights under California law, as described in our Privacy Policy.'),
  _Section('Miscellaneous',
      'These terms are the entire agreement between you and us for the service. If any provision is unenforceable, the rest still applies.'),
  _Section('Contact Us',
      'For questions about these terms, please contact us through the Contact Us page in the app.'),
];

class TermsScreen extends StatefulWidget {
  const TermsScreen({super.key});

  @override
  State<TermsScreen> createState() => _TermsScreenState();
}

class _TermsScreenState extends State<TermsScreen> {
  bool _loading = true;
  Map<String, String>? _cms;

  @override
  void initState() {
    super.initState();
    _fetchCms(context.read<ApiClient>(), 'terms_conditions').then((value) {
      if (mounted) {
        setState(() {
          _cms = value;
          _loading = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = _cms?['title'] ?? 'Terms & Conditions';
    final content = _cms?['content'];
    return _StaticScaffold(
      title: title,
      child: _loading
          ? const LoadingView(message: 'Loading...')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (content != null && content.isNotEmpty)
                  Text(content, style: AppText.dim.copyWith(height: 1.5))
                else
                  ..._kTermsSections.expand((s) => [
                        _heading(s.heading),
                        _paragraph(s.body),
                      ]),
              ],
            ),
    );
  }
}
