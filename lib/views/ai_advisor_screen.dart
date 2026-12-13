
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../services/ai_service.dart';
import '../services/firebase_service.dart';
import '../models/academic_models.dart';

class AiAdvisorScreen extends StatefulWidget {
  const AiAdvisorScreen({super.key});

  @override
  State<AiAdvisorScreen> createState() => _AiAdvisorScreenState();
}

class _AiAdvisorScreenState extends State<AiAdvisorScreen> {
  final AIService _aiService = AIService();
  final FirebaseService _firebaseService = FirebaseService();

  final TextEditingController _controller =
      TextEditingController();

  final List<Map<String, dynamic>> _messages = [];

  final ImagePicker _picker = ImagePicker();

  bool _isTyping = false;
  bool _isInitializing = true;

  Uint8List? _imageBytes;

  @override
  void initState() {
    super.initState();
    _initializeAI();
  }

  // ==========================================
  // INITIALIZE AI
  // ==========================================

  Future<void> _initializeAI() async {
    try {
      final List<Subject> currentSubjects =
          await _firebaseService
              .streamSubjects('sem_01')
              .first
              .timeout(const Duration(seconds: 20));

      final List<Map<String, dynamic>> savedHistory =
          await _firebaseService.loadChatHistory();

      _aiService.startChatWithContext(
        currentSubjects,
        previousHistory: savedHistory,
      );

      if (!mounted) return;

      setState(() {
        _messages.clear();

        // Restore previous conversation.
        bool hasConversation = false;

        for (final message in savedHistory) {
          if (message['role'] == 'system') {
            continue;
          }

          final role = message['role'] == 'assistant'
              ? 'ai'
              : 'user';

          _messages.add({
            'role': role,
            'text': message['content']?.toString() ?? '',
          });

          hasConversation = true;
        }

        // Show welcome message for a new conversation.
        if (!hasConversation) {
          _messages.add({
            'role': 'ai',
            'text':
                'Hello! I am Nexus, your personal AI companion. '
                'How are you doing today? Everything okay?',
          });
        }

        _isInitializing = false;
      });
    } catch (e, stackTrace) {
      debugPrint('AI Advisor initialization error: $e');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      setState(() {
        _messages.clear();

        _messages.add({
          'role': 'ai',
          'text':
              "I couldn't load your previous chat history. "
              "You can still chat with me!",
        });

        _isInitializing = false;
      });
    }
  }

  // ==========================================
  // DISPOSE
  // ==========================================

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // ==========================================
  // PICK IMAGE
  // ==========================================

  Future<void> _pickImage() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 70,
      );

      if (image != null) {
        final bytes = await image.readAsBytes();

        if (!mounted) return;

        setState(() {
          _imageBytes = bytes;
        });
      }
    } catch (e) {
      debugPrint('Error picking image: $e');
    }
  }

  // ==========================================
  // SEND MESSAGE
  // ==========================================

  Future<void> _handleSend() async {
    if (_isTyping) return;

    if (_controller.text.trim().isEmpty &&
        _imageBytes == null) {
      return;
    }

    final String userMsg = _controller.text.trim();

    final Uint8List? previewBytes = _imageBytes;

    final String? base64String = previewBytes != null
        ? base64Encode(previewBytes)
        : null;

    _controller.clear();

    setState(() {
      _messages.add({
        'role': 'user',
        'text': userMsg,
        'imageBytes': previewBytes,
      });

      _isTyping = true;
      _imageBytes = null;
    });

    final String response = await _aiService.sendMessage(
      userMsg,
      base64Image: base64String,
    );

    if (!mounted) return;

    setState(() {
      _messages.add({
        'role': 'ai',
        'text': response,
      });

      _isTyping = false;
    });

    // Save conversation to Firebase.
    try {
      await _firebaseService.saveChatHistory(
        _aiService.currentMemory,
      );
    } catch (e) {
      debugPrint('Chat history save error: $e');
    }
  }

  // ==========================================
  // CHAT BUBBLE
  // ==========================================

  Widget _buildMessage(Map<String, dynamic> msg) {
    final bool isMe = msg['role'] == 'user';

    final Uint8List? imageBytes =
        msg['imageBytes'] as Uint8List?;

    final String messageText =
        msg['text']?.toString() ?? '';

    return Align(
      alignment:
          isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.8,
        ),
        decoration: BoxDecoration(
          color: isMe
              ? Colors.indigoAccent
              : Colors.grey[800],
          borderRadius: BorderRadius.circular(16).copyWith(
            bottomRight: isMe
                ? const Radius.circular(0)
                : const Radius.circular(16),
            bottomLeft: isMe
                ? const Radius.circular(16)
                : const Radius.circular(0),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (imageBytes != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    imageBytes,
                    fit: BoxFit.cover,
                  ),
                ),
              ),

            if (messageText.isNotEmpty)
              Text(
                messageText,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // BUILD UI
  // ==========================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[900],

      appBar: AppBar(
        title: const Text('AI Academic Advisor'),
        backgroundColor: Colors.indigoAccent,
      ),

      body: Column(
        children: [
          // Chat messages
          Expanded(
            child: _isInitializing
                ? const Center(
                    child: CircularProgressIndicator(
                      color: Colors.indigoAccent,
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      return _buildMessage(_messages[index]);
                    },
                  ),
          ),

          // Typing indicator
          if (_isTyping)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Nexus is thinking...',
                  style: TextStyle(
                    color: Colors.indigoAccent,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ),

          // Image preview
          if (_imageBytes != null)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Stack(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Colors.indigoAccent,
                          width: 2,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(
                          _imageBytes!,
                          height: 90,
                          width: 90,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),

                    Positioned(
                      right: 4,
                      top: 4,
                      child: GestureDetector(
                        onTap: () {
                          setState(() {
                            _imageBytes = null;
                          });
                        },
                        child: const CircleAvatar(
                          radius: 10,
                          backgroundColor: Colors.red,
                          child: Icon(
                            Icons.close,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Input bar
          Container(
            padding: EdgeInsets.only(
              left: 4,
              right: 12,
              top: 12,
              bottom:
                  MediaQuery.of(context).padding.bottom + 12,
            ),
            color: Colors.grey[850],

            child: Row(
              children: [
                // Image picker
                IconButton(
                  icon: const Icon(
                    Icons.add_photo_alternate,
                    color: Colors.indigoAccent,
                    size: 28,
                  ),
                  onPressed:
                      _isTyping ? null : _pickImage,
                ),

                // Text input
                Expanded(
                  child: TextField(
                    controller: _controller,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _handleSend(),
                    style: const TextStyle(
                      color: Colors.white,
                    ),
                    decoration: InputDecoration(
                      hintText: _imageBytes != null
                          ? 'Add a caption...'
                          : 'Talk to Nexus...',
                      hintStyle: const TextStyle(
                        color: Colors.grey,
                      ),
                      filled: true,
                      fillColor: Colors.grey[900],
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding:
                          const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // Send button
                CircleAvatar(
                  backgroundColor: Colors.indigoAccent,
                  radius: 24,
                  child: IconButton(
                    icon: const Icon(
                      Icons.send,
                      color: Colors.white,
                    ),
                    onPressed:
                        _isTyping ? null : _handleSend,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
