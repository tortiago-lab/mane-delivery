import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class OrderChatScreen extends StatefulWidget {
  final String orderId;
  final String restaurantName;

  const OrderChatScreen({
    super.key,
    required this.orderId,
    required this.restaurantName,
  });

  @override
  State<OrderChatScreen> createState() => _OrderChatScreenState();
}

class _OrderChatScreenState extends State<OrderChatScreen> {
  static const Color primaryColor = Color(0xFF1C1C1C);
  static const Color primaryDarkColor = Color(0xFF1C1C1C);
  static const Color accentColor = Color(0xFFFFC400);
  static const Color backgroundColor = Color(0xFFFFFFFF);
  static const Color mutedColor = Color(0xFF74777C);

  static const List<String> quickMessages = [
    'Qual a previsão de entrega?',
    'Preciso alterar uma informação.',
    'Tenho uma observação sobre o pedido.',
  ];

  static final RegExp _phonePattern = RegExp(r'\d(?:[\s()./-]*\d){7,}');

  static final RegExp _contactWordPattern = RegExp(
    r'(w[\s._/-]*h[\s._/-]*a[\s._/-]*t[\s._/-]*s'
    r'(?:[\s._/-]*a[\s._/-]*p[\s._/-]*p)?'
    r'|w[\s._/-]*p[\s._/-]*p'
    r'|z[\s._/-]*a[\s._/-]*p'
    r'|w[\s._/-]*a[\s._/-]*m[\s._/-]*e)',
    caseSensitive: false,
  );

  final TextEditingController _messageController = TextEditingController();
  final FocusNode _messageFocusNode = FocusNode();

  bool _sending = false;
  bool _markingMessagesAsRead = false;

  String get _orderDocumentId {
    return widget.orderId.trim().replaceAll('#', '');
  }

  CollectionReference<Map<String, dynamic>> get _messages {
    return FirebaseFirestore.instance
        .collection('pedidos')
        .doc(_orderDocumentId)
        .collection('mensagens');
  }

  @override
  void dispose() {
    _messageController.dispose();
    _messageFocusNode.dispose();
    super.dispose();
  }

  bool _chatIsClosed(String status) {
    final normalized = status.trim().toLowerCase();

    return normalized == 'entregue' ||
        normalized == 'finalizado' ||
        normalized == 'concluído' ||
        normalized == 'concluido' ||
        normalized == 'cancelado' ||
        normalized == 'cancelada' ||
        normalized == 'recusado' ||
        normalized == 'recusada';
  }

  bool _containsBlockedContact(String text) {
    return _phonePattern.hasMatch(text) || _contactWordPattern.hasMatch(text);
  }

  Future<void> _sendMessage() async {
    final user = FirebaseAuth.instance.currentUser;
    final text = _messageController.text.trim();

    if (user == null || text.isEmpty || _sending) {
      return;
    }

    if (text.length > 500) {
      _showMessage('A mensagem pode ter no máximo 500 caracteres.');
      return;
    }

    if (_containsBlockedContact(text)) {
      _showMessage(
        'Por segurança, não envie telefone, WhatsApp ou links de contato.',
      );
      return;
    }

    setState(() {
      _sending = true;
    });

    try {
      await _messages.add({
        'senderId': user.uid,
        'senderType': 'customer',
        'text': text,
        'createdAt': FieldValue.serverTimestamp(),
        'readByCustomer': true,
        'readByRestaurant': false,
      });

      _messageController.clear();
      _messageFocusNode.requestFocus();
    } on FirebaseException catch (error) {
      _showMessage(
        error.code == 'permission-denied'
            ? 'Mensagem bloqueada ou sem permissão. Não envie telefone ou WhatsApp.'
            : 'Não foi possível enviar a mensagem.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
        });
      }
    }
  }

  Future<void> _markRestaurantMessagesAsRead(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> documents,
  ) async {
    if (_markingMessagesAsRead) {
      return;
    }

    final unreadDocuments = documents.where((document) {
      final data = document.data();

      return data['senderType'] == 'restaurant' &&
          data['readByCustomer'] != true;
    }).toList();

    if (unreadDocuments.isEmpty) {
      return;
    }

    _markingMessagesAsRead = true;

    try {
      final batch = FirebaseFirestore.instance.batch();

      for (final document in unreadDocuments) {
        batch.update(document.reference, {'readByCustomer': true});
      }

      await batch.commit();
    } catch (_) {
      // Uma nova tentativa acontecerá na próxima atualização do chat.
    } finally {
      _markingMessagesAsRead = false;
    }
  }

  void _useQuickMessage(String message) {
    _messageController.text = message;
    _messageController.selection = TextSelection.collapsed(
      offset: message.length,
    );
    _messageFocusNode.requestFocus();
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: primaryColor,
          behavior: SnackBarBehavior.fixed,
        ),
      );
  }

  String _formatTime(dynamic value) {
    if (value is! Timestamp) {
      return 'agora';
    }

    final date = value.toDate().toLocal();
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');

    return '$hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: primaryColor,
        elevation: 0,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Chat do pedido',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            Text(
              widget.restaurantName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: mutedColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('pedidos')
            .doc(_orderDocumentId)
            .snapshots(),
        builder: (context, orderSnapshot) {
          if (orderSnapshot.connectionState == ConnectionState.waiting &&
              !orderSnapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: accentColor),
            );
          }

          if (orderSnapshot.hasError ||
              orderSnapshot.data == null ||
              !orderSnapshot.data!.exists) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(30),
                child: Text(
                  'Não foi possível abrir o chat deste pedido.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: mutedColor),
                ),
              ),
            );
          }

          final orderData = orderSnapshot.data!.data() ?? {};
          final status = orderData['status']?.toString() ?? '';
          final chatClosed = _chatIsClosed(status);

          return Column(
            children: [
              _buildSafetyNotice(),
              if (!chatClosed) _buildQuickMessages(),
              Expanded(child: _buildMessages()),
              if (chatClosed) _buildClosedMessage() else _buildComposer(),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSafetyNotice() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      color: const Color(0xFFE8F3F3),
      child: const Row(
        children: [
          Icon(Icons.lock_outline_rounded, color: primaryColor, size: 17),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Por segurança, não compartilhe telefone, WhatsApp ou links de contato.',
              style: TextStyle(
                color: primaryColor,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickMessages() {
    return SizedBox(
      height: 54,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        scrollDirection: Axis.horizontal,
        itemCount: quickMessages.length,
        separatorBuilder: (context, index) => const SizedBox(width: 7),
        itemBuilder: (context, index) {
          return ActionChip(
            avatar: const Icon(
              Icons.bolt_rounded,
              color: primaryColor,
              size: 17,
            ),
            label: Text(quickMessages[index]),
            onPressed: () => _useQuickMessage(quickMessages[index]),
            backgroundColor: Colors.white,
            side: const BorderSide(color: Color(0xFFD7E7EA)),
            labelStyle: const TextStyle(
              color: primaryColor,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          );
        },
      ),
    );
  }

  Widget _buildMessages() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _messages
          .orderBy('createdAt', descending: true)
          .limit(100)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(25),
              child: Text(
                'Não foi possível carregar as mensagens.',
                style: TextStyle(color: mutedColor),
              ),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: accentColor),
          );
        }

        final documents = snapshot.data?.docs ?? [];

        WidgetsBinding.instance.addPostFrameCallback((_) {
          _markRestaurantMessagesAsRead(documents);
        });

        if (documents.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(30),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.forum_outlined,
                    color: Color(0xFF9AA8AA),
                    size: 55,
                  ),
                  SizedBox(height: 13),
                  Text(
                    'Nenhuma mensagem ainda',
                    style: TextStyle(
                      color: primaryColor,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Envie uma mensagem sobre seu pedido.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: mutedColor),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          reverse: true,
          padding: const EdgeInsets.fromLTRB(13, 10, 13, 18),
          itemCount: documents.length,
          itemBuilder: (context, index) {
            final data = documents[index].data();
            final fromCustomer = data['senderType'] == 'customer';
            final text = data['text']?.toString() ?? '';

            return Align(
              alignment: fromCustomer
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 330),
                margin: const EdgeInsets.only(bottom: 9),
                padding: const EdgeInsets.fromLTRB(13, 10, 13, 7),
                decoration: BoxDecoration(
                  color: fromCustomer ? primaryColor : Colors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(17),
                    topRight: const Radius.circular(17),
                    bottomLeft: Radius.circular(fromCustomer ? 17 : 4),
                    bottomRight: Radius.circular(fromCustomer ? 4 : 17),
                  ),
                  border: fromCustomer
                      ? null
                      : Border.all(color: const Color(0xFFDCE6E7)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      text,
                      style: TextStyle(
                        color: fromCustomer ? Colors.white : primaryDarkColor,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatTime(data['createdAt']),
                      style: TextStyle(
                        color: fromCustomer
                            ? Colors.white.withValues(alpha: 0.70)
                            : mutedColor,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildComposer() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xFFDDE7E8))),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _messageController,
                focusNode: _messageFocusNode,
                minLines: 1,
                maxLines: 4,
                maxLength: 500,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Digite sua mensagem...',
                  counterText: '',
                  filled: true,
                  fillColor: backgroundColor,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _sending ? null : _sendMessage,
              style: IconButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFFB8C4C6),
                minimumSize: const Size(48, 48),
              ),
              icon: _sending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.send_rounded),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildClosedMessage() {
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        color: const Color(0xFFE8ECEE),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_rounded, color: mutedColor, size: 18),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'Chat encerrado. As mensagens continuam disponíveis.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: mutedColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
