part of '../../main.dart';

/// Step 3: Material 3 Expressive AI Copilot Stage with bento-style selection
/// for Gemini, on-device GGUF models, custom endpoints, and zero-friction skip.
class AiCopilotStep extends StatefulWidget {
  final String initialProvider;
  final String initialModel;
  final String initialCustomCompatibility;
  final Map<String, String> initialApiKeys;
  final String initialCustomBaseUrl;
  final FutureOr<void> Function(Map<String, dynamic>) onSave;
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
  final LocalModelDownloadCoordinator _downloadCoordinator =
      LocalModelDownloadCoordinator.instance;

  late String _provider;
  late String _model;
  late String _customCompatibility;
  late Map<String, String> _apiKeys;
  late final TextEditingController _apiKeyController;
  late final TextEditingController _customBaseUrlController;

  bool _obscureApiKey = true;
  bool _isSelectedModelInstalled = false;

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
    unawaited(_refreshInstalledState());
  }

  Future<void> _refreshInstalledState() async {
    final model = _selectedLocalModel;
    final installed = await _downloadCoordinator.isInstalled(model);
    if (mounted && _model == model.id) {
      setState(() => _isSelectedModelInstalled = installed);
    }
  }

  @override
  void dispose() {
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
    if (provider == 'local') {
      unawaited(_refreshInstalledState());
    }
  }

  Future<void> _submit() async {
    _apiKeys[_provider] = _apiKeyController.text.trim();
    final result = widget.onSave({
      'provider': _provider,
      'model': _model,
      'customCompatibility': _customCompatibility,
      'apiKeys': _apiKeys,
      'customBaseUrl': _customBaseUrlController.text.trim(),
    });
    if (result is Future) {
      await result;
    }
    if (mounted) widget.onNext();
  }

  Future<void> _skip() async {
    final result = widget.onSave({'provider': 'disabled'});
    if (result is Future) {
      await result;
    }
    if (mounted) widget.onSkip();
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

  String _apiKeyHintForProvider(String provider) => switch (provider) {
    'gemini' => 'AIzaSy...',
    'openai' => 'sk-...',
    _ => '...',
  };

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
      setState(() {
        _model = selected;
        _isSelectedModelInstalled = false;
      });
      unawaited(_refreshInstalledState());
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = appL10nFor(appLocaleNotifier.value);
    final isLocal = _provider == 'local';
    final isCustom = _provider == 'custom';
    final localModel = _selectedLocalModel;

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
                    style: GoogleFonts.outfit(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l.onboardingGeminiSubtitle,
                    style: GoogleFonts.outfit(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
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
                  title: l.settingsAiProviderGemini,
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
                  title: l.settingsAiProviderOpenAi,
                  subtitle: l.onboardingAiOpenAiDesc,
                  icon: Icons.chat_bubble_outline_rounded,
                  colors: colors,
                ),
                _buildProviderTile(
                  id: 'mistral',
                  title: l.settingsAiProviderMistral,
                  subtitle: l.settingsAiProviderMistralDesc,
                  icon: Icons.bolt_rounded,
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
              ValueListenableBuilder<Map<String, LocalModelDownloadState>>(
                valueListenable: _downloadCoordinator,
                builder: (context, states, _) {
                  final dlState = states[localModel.id] ??
                      const LocalModelDownloadState();
                  final isInstalled =
                      _isSelectedModelInstalled ||
                      dlState.phase == LocalModelDownloadPhase.completed;
                  final pct = (dlState.progress * 100).clamp(0, 100).round();
                  final rem = formatModelRemainingTime(
                    dlState.estimatedRemainingTime,
                    l,
                  );

                  return SettingsGroup(
                    title: l.settingsAiLocalModel,
                    children: [
                      SettingsTile(
                        icon: Icons.memory_rounded,
                        title: localModel.name,
                        subtitle:
                            '${l.settingsAiLocalModelSize(localModel.sizeGb)} · ${_getLocalModelDescription(localModel, l)}',
                        trailing: const Icon(Icons.swap_horiz_rounded),
                        onTap: () => _showModelPicker(context, l),
                      ),
                      if (dlState.isDownloading) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      rem.isNotEmpty
                                          ? '${l.settingsAiLocalModelDownloading} $pct% · $rem'
                                          : '${l.settingsAiLocalModelDownloading} $pct%',
                                      style: GoogleFonts.outfit(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: colors.onSurface,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      AppHaptics.selection();
                                      _downloadCoordinator.cancel(
                                        localModel.id,
                                      );
                                    },
                                    child: Text(l.cancel),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              LinearProgressIndicator(
                                value: dlState.progress > 0
                                    ? dlState.progress
                                    : null,
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ],
                          ),
                        ),
                      ] else if (isInstalled)
                        SettingsTile(
                          icon: Icons.check_circle_rounded,
                          iconColor: colors.primary,
                          iconBackgroundColor: colors.primaryContainer,
                          title: l.settingsAiLocalModelInstalled,
                          trailing: const SizedBox.shrink(),
                        )
                      else ...[
                        if (dlState.hasError)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                            child: UntisStatusBanner(
                              message: l.settingsAiLocalModelError,
                              tone: UntisStatusTone.error,
                            ),
                          ),
                        SettingsTile(
                          icon: dlState.hasError
                              ? Icons.refresh_rounded
                              : Icons.download_rounded,
                          title: dlState.hasError
                              ? l.changelogRetry
                              : l.settingsAiLocalModelDownload,
                          trailing: const SizedBox.shrink(),
                          onTap: () {
                            AppHaptics.selection();
                            unawaited(_downloadCoordinator.start(localModel));
                          },
                        ),
                      ],
                    ],
                  );
                },
              )
            else
              SettingsGroup(
                title: l.settingsAiApiKey,
                children: [
                  _buildInputRow(
                    controller: _apiKeyController,
                    icon: Icons.key_rounded,
                    label: l.settingsAiApiKey,
                    hint: _apiKeyHintForProvider(_provider),
                    obscure: _obscureApiKey,
                    colors: colors,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureApiKey
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                      onPressed: () =>
                          setState(() => _obscureApiKey = !_obscureApiKey),
                    ),
                  ),
                  if (_provider == 'gemini' ||
                      _provider == 'openai' ||
                      _provider == 'mistral')
                    SettingsTile(
                      icon: Icons.open_in_new_rounded,
                      title: _provider == 'gemini'
                          ? l.onboardingGeminiGetApiKeyLink
                          : l.settingsAiApiKeyGet,
                      trailing: const SizedBox.shrink(),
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
                      hint: l.settingsAiCustomBaseUrlHint,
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
            onPressed: _skip,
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
    Widget? suffixIcon,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        autocorrect: false,
        enableSuggestions: false,
        style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w500),
        decoration: InputDecoration(
          icon: Icon(icon, color: colors.primary, size: 20),
          labelText: label,
          labelStyle: GoogleFonts.outfit(
            color: colors.onSurfaceVariant,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          hintText: hint,
          hintStyle: GoogleFonts.outfit(
            color: colors.onSurfaceVariant.withValues(alpha: 0.5),
          ),
          suffixIcon: suffixIcon,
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
      titleColor: isSelected ? colors.primary : null,
      subtitle: badge == null ? subtitle : '$badge · $subtitle',
      semanticsToggled: isSelected,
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
