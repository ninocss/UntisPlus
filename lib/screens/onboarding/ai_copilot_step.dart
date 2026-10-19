part of '../../main.dart';

/// Step 3: Material 3 Expressive AI Copilot Stage with bento-style selection
/// for Gemini, on-device GGUF models, custom endpoints, and zero-friction skip.
class AiCopilotStep extends StatefulWidget {
  final String initialProvider;
  final String initialModel;
  final String initialCustomCompatibility;
  final Map<String, String> initialApiKeys;
  final String initialCustomBaseUrl;
  final ValueChanged<Map<String, dynamic>> onSave;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  const AiCopilotStep({
    super.key,
    required this.initialProvider,
    required this.initialModel,
    required this.initialCustomCompatibility,
    required this.initialApiKeys,
    required this.initialCustomBaseUrl,
    required this.onSave,
    required this.onNext,
    required this.onSkip,
  });

  @override
  State<AiCopilotStep> createState() => _AiCopilotStepState();
}

class _AiCopilotStepState extends State<AiCopilotStep> {
  late String _provider;
  late String _model;
  late String _customCompatibility;
  late Map<String, String> _apiKeys;
  late final TextEditingController _apiKeyController;
  late final TextEditingController _customBaseUrlController;

  bool _isDownloading = false;
  double _downloadProgress = 0;
  CancelToken? _cancelToken;

  LocalModelInfo get _selectedLocalModel {
    return kLocalModels.firstWhere(
      (m) => m.id == _model,
      orElse: _defaultLocalModel,
    );
  }

  @override
  void initState() {
    super.initState();
    _provider = widget.initialProvider;
    _model = widget.initialModel;
    _customCompatibility = widget.initialCustomCompatibility;
    _apiKeys = Map.from(widget.initialApiKeys);
    _apiKeyController = TextEditingController(text: _apiKeys[_provider] ?? '');
    _customBaseUrlController = TextEditingController(
      text: widget.initialCustomBaseUrl,
    );
  }

  @override
  void dispose() {
    _cancelToken?.cancel();
    _apiKeyController.dispose();
    _customBaseUrlController.dispose();
    super.dispose();
  }

  void _onProviderChanged(String provider) {
    AppHaptics.selection();
    _apiKeys[_provider] = _apiKeyController.text.trim();
    setState(() {
      _provider = provider;
      _apiKeyController.text = _apiKeys[provider] ?? '';
      final models = _modelsForProvider(
        _provider,
        customCompatibility: _customCompatibility,
      );
      if (!models.contains(_model)) {
        _model = models.first;
      }
    });
  }

  void _submit() {
    _apiKeys[_provider] = _apiKeyController.text.trim();
    widget.onSave({
      'provider': _provider,
      'model': _model,
      'customCompatibility': _customCompatibility,
      'apiKeys': _apiKeys,
      'customBaseUrl': _customBaseUrlController.text.trim(),
    });
    widget.onNext();
  }

  String _getLocalModelDescription(LocalModelInfo model, AppL10n l) {
    switch (model.id) {
      case 'qwen3-0.6b-q4_k_m':
      case 'lfm2-1.2b-q4_k_m':
        return l.aiLocalModelDescSmall;
      case 'qwen3-1.7b-q4_k_m':
      case 'granite-4.0-h-micro-q4_k_m':
        return l.aiLocalModelDescBalanced;
      case 'qwen3-4b-instruct-2507-q4_k_m':
        return l.aiLocalModelDescMultilingual;
      case 'gemma-4-e2b-it-q4_k_m':
        return l.aiLocalModelDescHighQuality;
      case 'gemma-4-e4b-it-q4_k_m':
        return l.aiLocalModelDescStrong;
      default:
        return model.description;
    }
  }

  Future<void> _showModelPicker(BuildContext context, AppL10n l) async {
    final selected = await _showUnifiedOptionSheet<String>(
      context: context,
      title: l.onboardingSelectModel,
      options: [
        for (final model in kLocalModels)
          _SheetOption(
            value: model.id,
            title: model.name,
            subtitle:
                '${l.settingsAiLocalModelSize(model.sizeGb)} · ${_getLocalModelDescription(model, l)}',
            icon: Icons.memory_rounded,
            selected: model.id == _model,
          ),
      ],
    );
    if (selected != null && mounted) {
      AppHaptics.selection();
      setState(() => _model = selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = appL10nFor(appLocaleNotifier.value);
    final isLocal = _provider == 'local';
    final isCustom = _provider == 'custom';

    return M3StepContainer(
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.onboardingFeatureAiTitle,
                    style: untisThemeTextStyle(
                      context,
                      display: true,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l.onboardingGeminiSubtitle,
                    style: untisThemeTextStyle(
                      context,
                      fontSize: 14,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            SettingsGroup(
              title: l.settingsAiProvider,
              children: [
                _buildProviderTile(
                  id: 'gemini',
                  title: 'Google Gemini',
                  subtitle: l.onboardingAiGeminiDesc,
                  badge: l.onboardingAiBadgeRecommended,
                  icon: Icons.auto_awesome_rounded,
                  colors: colors,
                ),
                _buildProviderTile(
                  id: 'local',
                  title: l.settingsAiLocalModel,
                  subtitle: l.onboardingAiLocalDesc,
                  badge: l.onboardingAiBadgePrivate,
                  icon: Icons.memory_rounded,
                  colors: colors,
                ),
                _buildProviderTile(
                  id: 'openai',
                  title: 'OpenAI (ChatGPT)',
                  subtitle: l.onboardingAiOpenAiDesc,
                  icon: Icons.chat_bubble_outline_rounded,
                  colors: colors,
                ),
                _buildProviderTile(
                  id: 'custom',
                  title: l.settingsAiProviderCustom,
                  subtitle: l.onboardingAiCustomDesc,
                  icon: Icons.settings_ethernet_rounded,
                  colors: colors,
                ),
              ],
            ),
            if (isLocal)
              SettingsGroup(
                title: l.settingsAiLocalModel,
                children: [
                  SettingsTile(
                    icon: Icons.memory_rounded,
                    title: _selectedLocalModel.name,
                    subtitle:
                        '${l.settingsAiLocalModelSize(_selectedLocalModel.sizeGb)} · ${_getLocalModelDescription(_selectedLocalModel, l)}',
                    trailing: const Icon(Icons.swap_horiz_rounded),
                    onTap: () => _showModelPicker(context, l),
                  ),
                  if (_isDownloading)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                      child: LinearProgressIndicator(
                        value: _downloadProgress > 0 ? _downloadProgress : null,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  SettingsTile(
                    icon: Icons.download_rounded,
                    title: l.settingsAiLocalModelDownload,
                    trailing: null,
                    onTap: () {
                      // Trigger local download simulation or download start
                      setState(() {
                        _isDownloading = !_isDownloading;
                        _downloadProgress = 0.5;
                      });
                    },
                  ),
                ],
              )
            else
              SettingsGroup(
                title: l.settingsAiApiKey,
                children: [
                  _buildInputRow(
                    controller: _apiKeyController,
                    icon: Icons.key_rounded,
                    label: l.settingsAiApiKey,
                    hint: 'AIzaSy...',
                    obscure: true,
                    colors: colors,
                  ),
                  if (_provider == 'gemini' ||
                      _provider == 'openai' ||
                      _provider == 'mistral')
                    SettingsTile(
                      icon: Icons.open_in_new_rounded,
                      title: _provider == 'gemini'
                          ? l.onboardingGeminiGetApiKeyLink
                          : l.settingsAiApiKeyGet,
                      trailing: null,
                      onTap: () async {
                        final url = _settingsApiKeyPortalUrlForProvider(
                          _provider,
                        );
                        if (url.isNotEmpty) {
                          await url_launcher.launchUrlString(
                            url,
                            mode: url_launcher.LaunchMode.externalApplication,
                          );
                        }
                      },
                    ),
                  if (isCustom)
                    _buildInputRow(
                      controller: _customBaseUrlController,
                      icon: Icons.link_rounded,
                      label: l.settingsAiCustomBaseUrl,
                      hint: 'https://api.openai.com/v1',
                      colors: colors,
                    ),
                ],
              ),
            const SizedBox(height: 16),
          ],
        ),
      ),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          M3PillButton(
            label: l.onboardingNext,
            icon: Icons.arrow_forward_rounded,
            onPressed: _submit,
          ),
          const SizedBox(height: 8),
          M3PillButton(
            label: l.onboardingContinueWithoutAi,
            icon: Icons.chevron_right_rounded,
            isPrimary: false,
            onPressed: () {
              widget.onSave({'provider': 'disabled'});
              widget.onSkip();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildInputRow({
    required TextEditingController controller,
    required IconData icon,
    required String label,
    required String hint,
    required ColorScheme colors,
    bool obscure = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        style: untisThemeTextStyle(context, fontSize: 15),
        decoration: InputDecoration(
          icon: Icon(icon, color: colors.primary, size: 20),
          labelText: label,
          labelStyle: untisThemeTextStyle(
            context,
            color: colors.onSurfaceVariant,
            fontSize: 13,
          ),
          hintText: hint,
          hintStyle: untisThemeTextStyle(
            context,
            color: colors.onSurfaceVariant.withValues(alpha: 0.5),
          ),
          filled: false,
          fillColor: Colors.transparent,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
        ),
      ),
    );
  }

  Widget _buildProviderTile({
    required String id,
    required String title,
    required String subtitle,
    required IconData icon,
    required ColorScheme colors,
    String? badge,
  }) {
    final isSelected = _provider == id;
    return SettingsTile(
      icon: icon,
      iconColor: isSelected ? colors.onPrimary : colors.primary,
      iconBackgroundColor: isSelected
          ? colors.primary
          : colors.primary.withValues(alpha: 0.14),
      title: title,
      subtitle: badge == null ? subtitle : '$badge · $subtitle',
      trailing: Icon(
        isSelected
            ? Icons.radio_button_checked_rounded
            : Icons.radio_button_unchecked_rounded,
        color: isSelected ? colors.primary : colors.outlineVariant,
      ),
      onTap: () => _onProviderChanged(id),
    );
  }
}
