import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/customer_profile_validation.dart';

// Identidade visual oficial do Mané Delivery.
const Color _surfaceColor = Colors.white;
const Color _surfaceSoftColor = Color(0xFFF7F7F7);

const Color _accentColor = Color(0xFFFFC400);
const Color _textColor = Color(0xFF1B1B1B);
const Color _mutedColor = Color(0xFF74777C);

const Color _backgroundColor = Color(0xFFFFFFFF);
const Color _borderColor = Color(0xFFE8E8E8);
const Color _successColor = Color(0xFF43C77A);

class ProfileScreen extends StatefulWidget {
  final bool returnAfterSave;

  const ProfileScreen({super.key, this.returnAfterSave = false});

  @override
  State<ProfileScreen> createState() {
    return _ProfileScreenState();
  }
}

class _ProfileScreenState extends State<ProfileScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _nameController = TextEditingController();

  final TextEditingController _emailController = TextEditingController();

  final TextEditingController _phoneController = TextEditingController();

  final TextEditingController _streetController = TextEditingController();

  final TextEditingController _numberController = TextEditingController();

  final TextEditingController _neighborhoodController = TextEditingController();

  final TextEditingController _complementController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _editing = false;
  bool _profileExists = false;

  String? _errorMessage;

  User? get _currentUser {
    return FirebaseAuth.instance.currentUser;
  }

  DocumentReference<Map<String, dynamic>>? get _profileReference {
    final user = _currentUser;

    if (user == null) {
      return null;
    }

    return FirebaseFirestore.instance
        .collection('customer_profiles')
        .doc(user.uid);
  }

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _streetController.dispose();
    _numberController.dispose();
    _neighborhoodController.dispose();
    _complementController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    final reference = _profileReference;

    if (reference == null) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _errorMessage = 'Não foi possível identificar o cliente.';
      });

      return;
    }

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final document = await reference.get();

      if (!mounted) return;

      final data = document.data();

      final addressValue = data?['address'];

      final address = addressValue is Map
          ? Map<String, dynamic>.from(addressValue)
          : <String, dynamic>{};

      final savedName = data?['name']?.toString().trim() ?? '';
      final savedEmail = data?['email']?.toString().trim() ?? '';
      _nameController.text = savedName.isNotEmpty
          ? savedName
          : _currentUser?.displayName ?? '';
      _emailController.text = savedEmail.isNotEmpty
          ? savedEmail
          : _currentUser?.email ?? '';

      _phoneController.text = data?['phone']?.toString() ?? '';

      _streetController.text = address['street']?.toString() ?? '';

      _numberController.text = address['number']?.toString() ?? '';

      _neighborhoodController.text = address['neighborhood']?.toString() ?? '';

      _complementController.text = address['complement']?.toString() ?? '';

      final phoneDigits = _phoneController.text.replaceAll(RegExp(r'\D'), '');

      final profileComplete =
          validateCustomerEmail(data?['email']?.toString()) == null &&
          _nameController.text.trim().isNotEmpty &&
          (phoneDigits.length == 10 || phoneDigits.length == 11) &&
          _streetController.text.trim().isNotEmpty &&
          _numberController.text.trim().isNotEmpty &&
          _neighborhoodController.text.trim().isNotEmpty;

      setState(() {
        _profileExists = document.exists;
        _editing = !document.exists || !profileComplete;
        _loading = false;
      });
    } on FirebaseException catch (error) {
      if (!mounted) return;

      setState(() {
        _loading = false;

        _errorMessage = error.code == 'permission-denied'
            ? 'O Firebase ainda não permitiu carregar o perfil.'
            : 'Não foi possível carregar o perfil.';
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _errorMessage = 'Não foi possível carregar o perfil.';
      });
    }
  }

  String? _requiredValidator(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Campo obrigatório';
    }

    return null;
  }

  String? _phoneValidator(String? value) {
    final phone = value?.replaceAll(RegExp(r'\D'), '') ?? '';

    if (phone.isEmpty) {
      return 'Informe o telefone';
    }

    if (phone.length < 10) {
      return 'Informe um telefone válido';
    }

    return null;
  }

  String get _fullAddress {
    final street = _streetController.text.trim();
    final number = _numberController.text.trim();

    final neighborhood = _neighborhoodController.text.trim();

    final complement = _complementController.text.trim();

    var address = '$street, $number - $neighborhood';

    if (complement.isNotEmpty) {
      address += '\n$complement';
    }

    return address;
  }

  String get _initial {
    final name = _nameController.text.trim();

    if (name.isEmpty) {
      return 'C';
    }

    return name.substring(0, 1).toUpperCase();
  }

  String _formatPhone(String value) {
    final phone = value.replaceAll(RegExp(r'\D'), '');

    if (phone.length == 11) {
      return '(${phone.substring(0, 2)}) '
          '${phone.substring(2, 7)}-'
          '${phone.substring(7)}';
    }

    if (phone.length == 10) {
      return '(${phone.substring(0, 2)}) '
          '${phone.substring(2, 6)}-'
          '${phone.substring(6)}';
    }

    return value;
  }

  Future<void> _saveProfile() async {
    if (_saving) {
      return;
    }

    final valid = _formKey.currentState?.validate() ?? false;

    if (!valid) {
      return;
    }

    final reference = _profileReference;
    final user = _currentUser;

    if (reference == null || user == null) {
      _showMessage('Não foi possível identificar o cliente.', error: true);

      return;
    }

    setState(() {
      _saving = true;
    });

    try {
      final phone = _phoneController.text.replaceAll(RegExp(r'\D'), '');

      await reference.set({
        'userId': user.uid,
        'name': _nameController.text.trim(),
        'phone': phone,
        'email': _emailController.text.trim(),
        'address': {
          'street': _streetController.text.trim(),
          'number': _numberController.text.trim(),
          'neighborhood': _neighborhoodController.text.trim(),
          'complement': _complementController.text.trim(),
          'fullAddress': _fullAddress,
        },
        if (!_profileExists) 'createdAt': FieldValue.serverTimestamp(),
        'profileCompleted': true,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;

      setState(() {
        _saving = false;
        _editing = false;
        _profileExists = true;
      });

      if (widget.returnAfterSave) {
        Navigator.pop(context, true);
        return;
      }

      _showMessage('Perfil salvo com sucesso!');
    } on FirebaseException catch (error) {
      if (!mounted) return;

      setState(() {
        _saving = false;
      });

      _showMessage(
        error.code == 'permission-denied'
            ? 'O Firebase ainda não permitiu salvar o perfil.'
            : 'Não foi possível salvar o perfil.',
        error: true,
      );
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _saving = false;
      });

      _showMessage('Não foi possível salvar o perfil.', error: true);
    }
  }

  void _cancelEditing() {
    FocusScope.of(context).unfocus();
    _loadProfile();
  }

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                error
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_outline_rounded,
                color: Colors.white,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          backgroundColor: error ? const Color(0xFFB42318) : _successColor,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _backgroundColor,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: _accentColor,
          backgroundColor: _surfaceColor,
          onRefresh: _loadProfile,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: _buildHeader()),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: _buildBody(),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final displayName = _nameController.text.trim().isEmpty
        ? 'Meu perfil'
        : _nameController.text.trim();

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _accentColor,
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33FFC400),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Text(
              _initial,
              style: const TextStyle(
                color: Color(0xFF05090D),
                fontSize: 23,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _textColor,
                    fontSize: 25,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.7,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _profileExists
                      ? 'Seus dados para pedidos e entrega'
                      : 'Complete seus dados para pedir mais rápido',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _mutedColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (widget.returnAfterSave)
            IconButton(
              tooltip: 'Voltar',
              onPressed: () => Navigator.maybePop(context),
              style: IconButton.styleFrom(
                backgroundColor: _surfaceSoftColor,
                foregroundColor: _textColor,
                side: const BorderSide(color: _borderColor),
              ),
              icon: const Icon(Icons.close_rounded),
            )
          else if (_profileExists && !_loading && !_editing)
            IconButton(
              tooltip: 'Editar perfil',
              onPressed: () => setState(() => _editing = true),
              style: IconButton.styleFrom(
                backgroundColor: _surfaceSoftColor,
                foregroundColor: _accentColor,
                side: const BorderSide(color: _borderColor),
              ),
              icon: const Icon(Icons.edit_rounded),
            ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const SizedBox(
        height: 340,
        child: Center(child: CircularProgressIndicator(color: _accentColor)),
      );
    }

    if (_errorMessage != null) return _buildErrorCard();
    if (_editing) return _buildProfileForm();

    return _buildProfileInformation();
  }

  Widget _buildErrorCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _surfaceColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        children: [
          Container(
            width: 74,
            height: 74,
            decoration: BoxDecoration(
              color: const Color(0xFF351514),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF62302C)),
            ),
            child: const Icon(
              Icons.cloud_off_rounded,
              color: Color(0xFFFF7E76),
              size: 37,
            ),
          ),
          const SizedBox(height: 17),
          Text(
            _errorMessage!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _textColor,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 19),
          FilledButton.icon(
            onPressed: _loadProfile,
            style: FilledButton.styleFrom(
              backgroundColor: _accentColor,
              foregroundColor: const Color(0xFF1C1C1C),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text(
              'Tentar novamente',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!_profileExists) ...[
            _buildWelcomeCard(),
            const SizedBox(height: 16),
          ],
          _buildFormCard(
            title: 'Dados pessoais',
            subtitle: 'Quem vai receber o pedido',
            icon: Icons.person_outline_rounded,
            children: [
              _buildTextField(
                controller: _nameController,
                label: 'Nome completo',
                icon: Icons.person_outline_rounded,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                validator: _requiredValidator,
              ),
              const SizedBox(height: 13),
              _buildTextField(
                controller: _phoneController,
                label: 'Telefone',
                icon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                validator: _phoneValidator,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(11),
                ],
              ),
              const SizedBox(height: 13),
              _buildTextField(
                controller: _emailController,
                label: 'E-mail',
                icon: Icons.alternate_email_rounded,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                inputFormatters: [LengthLimitingTextInputFormatter(254)],
                validator: validateCustomerEmail,
              ),
              const SizedBox(height: 8),
              const Text(
                'Usaremos este e-mail para preencher seus pagamentos online.',
                style: TextStyle(color: _mutedColor, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildFormCard(
            title: 'Endereço principal',
            subtitle: 'Onde você costuma receber',
            icon: Icons.location_on_outlined,
            children: [
              _buildTextField(
                controller: _streetController,
                label: 'Rua',
                icon: Icons.route_outlined,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                validator: _requiredValidator,
              ),
              const SizedBox(height: 13),
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < 430) {
                    return Column(
                      children: [
                        _buildTextField(
                          controller: _numberController,
                          label: 'Número',
                          icon: Icons.numbers_rounded,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                          validator: _requiredValidator,
                        ),
                        const SizedBox(height: 13),
                        _buildTextField(
                          controller: _neighborhoodController,
                          label: 'Bairro',
                          icon: Icons.map_outlined,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          validator: _requiredValidator,
                        ),
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: _buildTextField(
                          controller: _numberController,
                          label: 'Número',
                          icon: Icons.numbers_rounded,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                          validator: _requiredValidator,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 3,
                        child: _buildTextField(
                          controller: _neighborhoodController,
                          label: 'Bairro',
                          icon: Icons.map_outlined,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          validator: _requiredValidator,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 13),
              _buildTextField(
                controller: _complementController,
                label: 'Complemento (opcional)',
                icon: Icons.home_outlined,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _saveProfile(),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton.icon(
              onPressed: _saving ? null : _saveProfile,
              style: FilledButton.styleFrom(
                backgroundColor: _accentColor,
                foregroundColor: const Color(0xFF1C1C1C),
                disabledBackgroundColor: _accentColor.withValues(alpha: 0.45),
                disabledForegroundColor: const Color(0x9905090D),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              icon: _saving
                  ? const SizedBox(
                      width: 21,
                      height: 21,
                      child: CircularProgressIndicator(
                        color: Color(0xFF05090D),
                        strokeWidth: 2.5,
                      ),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(
                _saving ? 'Salvando...' : 'Salvar meus dados',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          if (_profileExists) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: TextButton(
                onPressed: _saving ? null : _cancelEditing,
                style: TextButton.styleFrom(foregroundColor: _mutedColor),
                child: const Text(
                  'Cancelar edição',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWelcomeCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4C2),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFFE37A)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _accentColor,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.waving_hand_rounded,
              color: Color(0xFF05090D),
              size: 24,
            ),
          ),
          SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Complete seu perfil',
                  style: TextStyle(
                    color: _textColor,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Seus próximos pedidos ficam mais rápidos com os dados salvos.',
                  style: TextStyle(
                    color: _mutedColor,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: _surfaceColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _borderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x3D000000),
            blurRadius: 16,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: _accentColor,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: const Color(0xFF1C1C1C), size: 22),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: _textColor,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: _mutedColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          ...children,
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    TextCapitalization textCapitalization = TextCapitalization.none,
    String? Function(String?)? validator,
    List<TextInputFormatter>? inputFormatters,
    ValueChanged<String>? onSubmitted,
    Iterable<String>? autofillHints,
  }) {
    return TextFormField(
      controller: controller,
      autofillHints: autofillHints,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      validator: validator,
      inputFormatters: inputFormatters,
      onFieldSubmitted: onSubmitted,
      cursorColor: _accentColor,
      style: const TextStyle(
        color: _textColor,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: _mutedColor),
        prefixIcon: Icon(icon, color: _accentColor),
        filled: true,
        fillColor: _surfaceSoftColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _accentColor, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFFF7E76)),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFFF7E76), width: 1.5),
        ),
      ),
    );
  }

  Widget _buildProfileInformation() {
    return Column(
      children: [
        _buildProfileHero(),
        const SizedBox(height: 16),
        _buildInformationCard(
          title: 'Dados pessoais',
          icon: Icons.person_outline_rounded,
          children: [
            _buildInformationItem(
              icon: Icons.person_rounded,
              label: 'Nome',
              value: _nameController.text.trim(),
            ),
            const SizedBox(height: 13),
            Container(height: 1, color: _borderColor),
            const SizedBox(height: 13),
            _buildInformationItem(
              icon: Icons.phone_rounded,
              label: 'Telefone',
              value: _formatPhone(_phoneController.text),
            ),
            if (_emailController.text.trim().isNotEmpty) ...[
              const SizedBox(height: 13),
              Container(height: 1, color: _borderColor),
              const SizedBox(height: 13),
              _buildInformationItem(
                icon: Icons.alternate_email_rounded,
                label: 'E-mail',
                value: _emailController.text.trim(),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        _buildInformationCard(
          title: 'Endereço principal',
          icon: Icons.location_on_outlined,
          children: [
            _buildInformationItem(
              icon: Icons.home_rounded,
              label: 'Entregar em',
              value: _fullAddress,
            ),
          ],
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 55,
          child: FilledButton.icon(
            onPressed: () => setState(() => _editing = true),
            style: FilledButton.styleFrom(
              backgroundColor: _accentColor,
              foregroundColor: const Color(0xFF1C1C1C),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(17),
              ),
            ),
            icon: const Icon(Icons.edit_rounded),
            label: const Text(
              'Editar meus dados',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: _surfaceSoftColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _borderColor),
          ),
          child: const Row(
            children: [
              Icon(Icons.lock_outline_rounded, color: _successColor),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Seus dados ficam vinculados somente à sua conta.',
                  style: TextStyle(
                    color: _mutedColor,
                    fontSize: 12,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProfileHero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _surfaceColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _borderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x3D000000),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: _accentColor,
              shape: BoxShape.circle,
            ),
            child: Text(
              _initial,
              style: const TextStyle(
                color: Color(0xFF05090D),
                fontSize: 26,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _nameController.text.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _textColor,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 5),
                const Row(
                  children: [
                    Icon(
                      Icons.verified_rounded,
                      color: _successColor,
                      size: 16,
                    ),
                    SizedBox(width: 5),
                    Text(
                      'Perfil pronto para pedir',
                      style: TextStyle(
                        color: _successColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Icon(Icons.auto_awesome_rounded, color: _accentColor, size: 24),
        ],
      ),
    );
  }

  Widget _buildInformationCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: _surfaceColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _accentColor.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _accentColor.withValues(alpha: 0.22),
                  ),
                ),
                child: Icon(icon, color: _accentColor, size: 21),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  color: _textColor,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }

  Widget _buildInformationItem({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: _surfaceSoftColor,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: _borderColor),
          ),
          child: Icon(icon, color: _accentColor, size: 19),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: _mutedColor,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: const TextStyle(
                  color: _textColor,
                  fontSize: 14.5,
                  height: 1.35,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
