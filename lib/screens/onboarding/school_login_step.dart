part of '../../main.dart';

/// Step 2: Material 3 Expressive School Search & Login Stage.
/// Supports universal directory search, manual WebUntis server/school entry,
/// password vs login key switching, and 2FA OTP verification.
class SchoolLoginStep extends StatefulWidget {
  final TextEditingController serverController;
  final TextEditingController schoolController;
  final TextEditingController userController;
  final TextEditingController passwordController;
  final TextEditingController twoFactorController;
  final bool isLoggingIn;
  final bool requiresTwoFactor;
  final bool useLoginKey;
  final ValueChanged<bool> onUseLoginKeyChanged;
  final Future<void> Function() onLogin;
  final VoidCallback onDemoModeSelected;
  final bool accountOnly;

  const SchoolLoginStep({
    super.key,
    required this.serverController,
    required this.schoolController,
    required this.userController,
    required this.passwordController,
    required this.twoFactorController,
    required this.isLoggingIn,
    required this.requiresTwoFactor,
    required this.useLoginKey,
    required this.onUseLoginKeyChanged,
    required this.onLogin,
    required this.onDemoModeSelected,
    this.accountOnly = false,
  });

  @override
  State<SchoolLoginStep> createState() => _SchoolLoginStepState();
}

class _SchoolLoginStepState extends State<SchoolLoginStep> {
  final SchoolDirectoryRepository _directoryRepo = SchoolDirectoryRepository();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  List<SchoolSearchResult> _searchResults = [];
  String _searchQuery = '';
  String? _selectedSchoolDisplayName;
  bool _isSearching = false;
  bool _searchError = false;
  bool _manualSchoolEntry = false;
  bool _obscurePassword = true;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _directoryRepo.close();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    final trimmed = query.trim();
    setState(() {
      _searchQuery = query;
      _searchError = false;
      if (trimmed.length < 2) {
        _isSearching = false;
        _searchResults = [];
      }
    });
    if (trimmed.length < 2) return;

    _debounce = Timer(const Duration(milliseconds: 350), () async {
      if (!mounted) return;
      setState(() {
        _isSearching = true;
        _searchError = false;
      });
      try {
        final results = await _directoryRepo.search(trimmed);
        if (mounted) {
          setState(() {
            _searchResults = results;
            _isSearching = false;
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _isSearching = false;
            _searchError = true;
          });
        }
      }
    });
  }

  void _clearSelectedSchool() {
    AppHaptics.selection();
    setState(() {
      _selectedSchoolDisplayName = null;
      widget.schoolController.clear();
      widget.serverController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l = appL10nFor(appLocaleNotifier.value);
    final hasSelectedSchool =
        widget.schoolController.text.isNotEmpty &&
        widget.serverController.text.isNotEmpty;

    final showSearch = !_manualSchoolEntry && !hasSelectedSchool;

    return M3StepContainer(
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            Text(
              l.onboardingSchoolLoginTitle,
              style: GoogleFonts.outfit(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              l.onboardingSchoolLoginSubtitle,
              style: GoogleFonts.outfit(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),

            if (showSearch) ...[
              UntisSearchBar(
                controller: _searchController,
                focusNode: _searchFocus,
                hintText: l.loginSearchHint,
                clearTooltip: l.aiClearInput,
                hasText: _searchQuery.isNotEmpty,
                onChanged: _onSearchChanged,
                onClear: () => _onSearchChanged(''),
              ),
              const SizedBox(height: 14),

              if (_isSearching)
                const UntisLoadingState(topPadding: 32)
              else if (_searchError)
                UntisStatusBanner(
                  message: l.loginConnectionError,
                  tone: UntisStatusTone.error,
                )
              else if (_searchResults.isNotEmpty)
                SettingsGroup(
                  children: [
                    for (final school in _searchResults)
                      SettingsTile(
                        icon: Icons.school_rounded,
                        title: school.displayName,
                        subtitle: school.address.isNotEmpty
                            ? school.address
                            : school.loginName,
                        onTap: () {
                          AppHaptics.selection();
                          setState(() {
                            _selectedSchoolDisplayName = school.displayName;
                            widget.schoolController.text = school.loginName;
                            widget.serverController.text = school.serverUrl;
                            _searchResults = [];
                          });
                        },
                      ),
                  ],
                )
              else if (_searchQuery.trim().length >= 2)
                buildUnifiedEmptyState(
                  context: context,
                  compact: true,
                  icon: Icons.search_off_rounded,
                  title: l.loginNoSchoolsFound,
                  hint: l.loginManualEntry,
                )
              else
                buildUnifiedEmptyState(
                  context: context,
                  compact: true,
                  icon: Icons.school_outlined,
                  title: l.loginSearchSchool,
                  hint: l.loginSearchHint,
                ),
            ] else ...[
              if (hasSelectedSchool && !_manualSchoolEntry)
                SettingsGroup(
                  children: [
                    SettingsTile(
                      icon: Icons.school_rounded,
                      iconColor: colors.onPrimaryContainer,
                      iconBackgroundColor: colors.primaryContainer,
                      title:
                          _selectedSchoolDisplayName ??
                          widget.schoolController.text,
                      subtitle: widget.serverController.text,
                      trailing: IconButton(
                        tooltip: l.loginChangeSchool,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: _clearSelectedSchool,
                      ),
                      onTap: _clearSelectedSchool,
                    ),
                  ],
                ),

              if (_manualSchoolEntry)
                SettingsGroup(
                  children: [
                    _buildField(
                      context,
                      controller: widget.serverController,
                      label: l.loginServer,
                      hint: 'tipo.webuntis.com',
                      icon: Icons.dns_rounded,
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.next,
                    ),
                    _buildField(
                      context,
                      controller: widget.schoolController,
                      label: l.loginSchool,
                      hint: 'schulname',
                      icon: Icons.location_city_rounded,
                      textInputAction: TextInputAction.next,
                    ),
                  ],
                ),

              SettingsGroup(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(
                            value: false,
                            label: Text(
                              l.loginCredentialModePassword,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            icon: const Icon(Icons.lock_rounded, size: 18),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text(
                              l.loginCredentialModeLoginKey,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            icon: const Icon(Icons.key_rounded, size: 18),
                          ),
                        ],
                        selected: {widget.useLoginKey},
                        onSelectionChanged: (selection) {
                          AppHaptics.selection();
                          widget.onUseLoginKeyChanged(selection.first);
                        },
                      ),
                    ),
                  ),
                  _buildField(
                    context,
                    controller: widget.userController,
                    label: l.loginUsername,
                    hint: l.loginUsername,
                    icon: Icons.person_rounded,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.username],
                  ),
                  _buildField(
                    context,
                    controller: widget.passwordController,
                    label: widget.useLoginKey
                        ? l.loginLoginKey
                        : l.loginPassword,
                    hint: '••••••••',
                    icon: widget.useLoginKey
                        ? Icons.key_rounded
                        : Icons.lock_rounded,
                    obscure: _obscurePassword,
                    textInputAction: widget.requiresTwoFactor
                        ? TextInputAction.next
                        : TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: widget.requiresTwoFactor
                        ? null
                        : (_) {
                            if (!widget.isLoggingIn) {
                              unawaited(widget.onLogin());
                            }
                          },
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                  if (widget.requiresTwoFactor)
                    _buildField(
                      context,
                      controller: widget.twoFactorController,
                      label: l.loginTwoFactorCode,
                      hint: '123456',
                      icon: Icons.security_rounded,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      onSubmitted: (_) {
                        if (!widget.isLoggingIn) {
                          unawaited(widget.onLogin());
                        }
                      },
                    ),
                ],
              ),

              if (widget.useLoginKey) ...[
                UntisStatusBanner(
                  message: l.loginLoginKeyHint,
                  tone: UntisStatusTone.info,
                ),
                const SizedBox(height: 12),
              ],

              if (widget.requiresTwoFactor) ...[
                UntisStatusBanner(
                  message: l.loginTwoFactorHint,
                  tone: UntisStatusTone.warning,
                ),
                const SizedBox(height: 12),
              ],
            ],
          ],
        ),
      ),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showSearch) ...[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      AppHaptics.selection();
                      setState(() => _manualSchoolEntry = true);
                    },
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: Text(
                      l.loginManualShort,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26),
                      ),
                      side: BorderSide(
                        color: colors.outlineVariant.withValues(alpha: 0.6),
                        width: 1.2,
                      ),
                    ),
                  ),
                ),
                if (!widget.accountOnly) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: widget.isLoggingIn
                          ? null
                          : widget.onDemoModeSelected,
                      icon: const Icon(Icons.science_rounded, size: 18),
                      label: Text(
                        l.loginDemoShort,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26),
                        ),
                        side: BorderSide(
                          color: colors.outlineVariant.withValues(alpha: 0.6),
                          width: 1.2,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ] else ...[
            M3PillButton(
              label: widget.requiresTwoFactor
                  ? l.loginVerifyButton
                  : l.loginButton,
              icon: Icons.arrow_forward_rounded,
              isLoading: widget.isLoggingIn,
              onPressed: widget.onLogin,
            ),
            if (_manualSchoolEntry) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () {
                  AppHaptics.selection();
                  setState(() {
                    _manualSchoolEntry = false;
                    _selectedSchoolDisplayName = null;
                    widget.schoolController.clear();
                    widget.serverController.clear();
                  });
                },
                icon: const Icon(Icons.search_rounded, size: 16),
                label: Text(
                  l.loginSwitchToSearch,
                  style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildField(
    BuildContext context, {
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    Iterable<String>? autofillHints,
    ValueChanged<String>? onSubmitted,
    Widget? suffixIcon,
  }) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        autofillHints: autofillHints,
        autocorrect: false,
        enableSuggestions: false,
        onSubmitted: onSubmitted,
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
            color: colors.onSurfaceVariant.withValues(alpha: 0.55),
            fontSize: 14,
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
}
