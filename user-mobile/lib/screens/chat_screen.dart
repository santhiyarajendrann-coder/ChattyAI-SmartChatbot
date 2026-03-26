import 'dart:async';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/firebase_service.dart';
import '../services/gemini_service.dart';
import '../services/auth_service.dart';
import 'login_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class Message {
  final String text;
  final bool isUser;
  final DateTime timestamp;

  Message({required this.text, required this.isUser, required this.timestamp});
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final List<Message> _messages = [];
  final FirebaseService _firebaseService = FirebaseService();
  final GeminiService _geminiService = GeminiService();
  final AuthService _authService = AuthService();
  bool _isLoading = false;
  bool _isInit = false;
  String? _currentSessionId;
  bool _isFirstMessage = true;

  final FocusNode _focusNode = FocusNode();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  StreamSubscription<QuerySnapshot>? _messagesSubscription;

  @override
  void initState() {
    super.initState();
    _initializeServices();
    _initializeSession();
    _focusNode.addListener(() {
      setState(() {}); // Update to show/hide focused border
    });
  }

  Future<void> _initializeSession() async {
    final user = _authService.currentUser;
    if (user != null) {
      _currentSessionId = await _firebaseService.getOrCreateCurrentSession(user.uid);
      _loadCurrentSessionMessages();
    }
  }

  void _loadCurrentSessionMessages() {
    final user = _authService.currentUser;
    if (user == null || _currentSessionId == null) return;

    _messagesSubscription?.cancel();
    _messagesSubscription = _firebaseService
        .getSessionMessages(user.uid, _currentSessionId!)
        .listen((snapshot) {
      if (!mounted) return;
      final messages = snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return Message(
          text: data['text'] ?? '',
          isUser: data['isUser'] ?? false,
          timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
        );
      }).toList();
      // Don't overwrite optimistic user message with empty snapshot while loading
      if (messages.isEmpty && _messages.isNotEmpty && _isLoading) return;
      setState(() {
        _messages.clear();
        _messages.addAll(messages);
      });
    });
  }

  @override
  void dispose() {
    _messagesSubscription?.cancel();
    _focusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _initializeServices() async {
    final config = await _firebaseService.getGeminiConfig();
    final apiKey = config['apiKey'];
    final modelName = config['model'];
    
    if (apiKey != null) {
      await _geminiService.init(apiKey, modelName: modelName);
      setState(() {
        _isInit = true;
      });
    }
  }

  void _sendMessage() async {
    if (_controller.text.isEmpty || !_isInit) return;
    _focusNode.unfocus();

    final user = _authService.currentUser;
    if (user == null) return;

    // Ensure we have a session
    if (_currentSessionId == null) {
      _currentSessionId = await _firebaseService.getOrCreateCurrentSession(user.uid);
      _loadCurrentSessionMessages();
    }

    final userMessage = _controller.text;
    _controller.clear();

    // Optimistically add user message and show chat + loader immediately
    setState(() {
      _messages.add(Message(text: userMessage, isUser: true, timestamp: DateTime.now()));
      _isLoading = true;
    });

    // Update session title with first message
    if (_isFirstMessage && _currentSessionId != null) {
      final title = userMessage.length > 30 
          ? '${userMessage.substring(0, 30)}...' 
          : userMessage;
      await _firebaseService.updateSessionTitle(user.uid, _currentSessionId!, title);
      _isFirstMessage = false;
    }

    // Save user message to Firestore
    if (_currentSessionId != null) {
      await _firebaseService.saveMessage(user.uid, _currentSessionId!, userMessage, true);
    }

    // 1. Fetch all college data from database for context
    final collegeData = await _firebaseService.getAllCollegeData();
    
    // 2. Get conversation history for better context
    final conversationHistory = await _firebaseService.getConversationHistory(
      user.uid,
      _currentSessionId!,
      limit: 6, // Last 3 exchanges (6 messages)
    );

    // 3. Generate intelligent response using RAG
    final finalResponse = await _geminiService.generateIntelligentResponse(
      userMessage,
      collegeData,
      conversationHistory,
    );

    // Save bot response to Firestore
    if (_currentSessionId != null) {
      await _firebaseService.saveMessage(user.uid, _currentSessionId!, finalResponse, false);
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Colors.white,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.menu, color: Color(0xFF0F172A)),
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        centerTitle: true,
        title: const Text(
          'Chatty AI',
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontWeight: FontWeight.bold,
            fontSize: 22,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.pencil, color: Color(0xFF0F172A)),
            onPressed: () {
              _startNewChat();
            },
            tooltip: 'New Chat',
          ),
          const SizedBox(width: 8),
        ],
      ),
      drawer: _buildDrawer(),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.opaque,
        child: Column(
          children: [
            Expanded(
              child: _messages.isEmpty ? _buildWelcomeScreen() : _buildChatList(),
            ),
            _buildInputArea(),
          ],
        ),
      ),
    );
  }

  Widget _buildChatList() {
    final top = MediaQuery.of(context).padding.top + kToolbarHeight;
    final itemCount = _messages.length + (_isLoading ? 1 : 0);
    return ListView.builder(
      reverse: true, // Build from bottom, newest messages at bottom
      padding: EdgeInsets.fromLTRB(16, top + 16, 16, 4), // Minimal bottom padding
      itemCount: itemCount,
      itemBuilder: (context, index) {
        // In reverse mode, index 0 is the last item (newest message)
        // Loading indicator appears at the bottom (index 0)
        if (_isLoading && index == 0) {
          return _buildLoadingBubble();
        }
        // Calculate actual message index in reverse
        // In reverse ListView: index 0 = last array item, index 1 = second last, etc.
        // If loading: skip index 0 (loading), so messageIndex = _messages.length - index
        // If not loading: messageIndex = _messages.length - index - 1
        final messageIndex = _isLoading 
            ? _messages.length - index 
            : _messages.length - index - 1;
        final msg = _messages[messageIndex];
        return _buildMessageBubble(msg);
      },
    );
  }

  Widget _buildLoadingBubble() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: const SizedBox(
          height: 24,
          width: 24,
          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF5B3689)),
        ),
      ),
    );
  }

  Widget _buildWelcomeScreen() {
    final top = MediaQuery.of(context).padding.top + kToolbarHeight;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 24 + top, 24, 12),
      child: Column(
        children: [
          const SizedBox(height: 40),
          Center(
            child: Image.asset(
              'assets/logo.png',
              height: 100,
              width: 100,
              errorBuilder: (context, error, stackTrace) => Icon(
                LucideIcons.bot,
                size: 80,
                color: Colors.grey.shade300,
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Chatty AI',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Your friendly AI assistant',
            style: TextStyle(
              fontSize: 16,
              color: Color(0xFF8E9AAF),
            ),
          ),
          const SizedBox(height: 32),
          const Text(
            'What I can do',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: Color(0xFF8E9AAF),
            ),
          ),
          const SizedBox(height: 20),
          _buildCapabilityCard(
            'Answer all your questions.',
            '(Just ask me anything you like!)',
          ),
          const SizedBox(height: 12),
          _buildCapabilityCard(
            'Generate all the text you want.',
            '(essays, articles, reports, stories, & more)',
          ),
          const SizedBox(height: 12),
          const Text(
            'These are just a few examples of what Chatty AI can do.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Color(0xFF8E9AAF),
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCapabilityCard(String title, String subtitle) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFF8E9AAF),
              fontWeight: FontWeight.w500,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(
              color: Color(0xFF8E9AAF),
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(Message msg) {
    return Align(
      alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        decoration: BoxDecoration(
          color: msg.isUser ? const Color(0xFF5B3689) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: msg.isUser ? const Radius.circular(16) : Radius.zero,
            bottomRight: msg.isUser ? Radius.zero : const Radius.circular(16),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: _buildFormattedText(
          msg.text,
          color: msg.isUser ? Colors.white : const Color(0xFF1E293B),
          fontSize: 16,
        ),
      ),
    );
  }

  // Parse markdown bold (**text**) and return RichText widget
  Widget _buildFormattedText(String text, {required Color color, required double fontSize}) {
    final List<TextSpan> spans = [];
    final RegExp boldRegex = RegExp(r'\*\*(.*?)\*\*');
    
    int lastIndex = 0;
    final matches = boldRegex.allMatches(text);
    
    for (final match in matches) {
      // Add text before the match
      if (match.start > lastIndex) {
        spans.add(TextSpan(
          text: text.substring(lastIndex, match.start),
          style: TextStyle(color: color, fontSize: fontSize),
        ));
      }
      
      // Add bold text
      spans.add(TextSpan(
        text: match.group(1),
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.bold,
        ),
      ));
      
      lastIndex = match.end;
    }
    
    // Add remaining text
    if (lastIndex < text.length) {
      spans.add(TextSpan(
        text: text.substring(lastIndex),
        style: TextStyle(color: color, fontSize: fontSize),
      ));
    }
    
    // If no matches found, return regular text
    if (spans.isEmpty) {
      return Text(
        text,
        style: TextStyle(color: color, fontSize: fontSize),
      );
    }
    
    return RichText(
      text: TextSpan(children: spans),
    );
  }

  Widget _buildInputArea() {
    bool isFocused = _focusNode.hasFocus;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Row(
          children: [
            Expanded(
              child: Container(
                height: 56, // Match send button height
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: isFocused ? const Color(0xFFF5F0FA) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isFocused ? const Color(0xFF5B3689) : Colors.transparent,
                    width: 1.5,
                  ),
                ),
                child: Center(
                  child: TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    style: const TextStyle(color: Color(0xFF0F172A)),
                    decoration: const InputDecoration(
                      hintText: 'Ask me anything...',
                      hintStyle: TextStyle(color: Color(0xFF8E9AAF)),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            GestureDetector(
              onTap: _sendMessage,
              child: Container(
                height: 56,
                width: 56,
                decoration: const BoxDecoration(
                  color: Color(0xFF5B3689),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x335B3689),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(LucideIcons.send, color: Colors.white, size: 28),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawer() {
    final user = _authService.currentUser;
    if (user == null) {
      return const Drawer();
    }

    return Drawer(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topRight: Radius.zero,
          bottomRight: Radius.zero,
        ),
      ),
      backgroundColor: Colors.white,
      child: Column(
        children: [
          // Search Bar Section
          Container(
            padding: const EdgeInsets.fromLTRB(16, 60, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.search,
                          color: Color(0xFF8E9AAF),
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            style: const TextStyle(
                              color: Color(0xFF0F172A),
                              fontSize: 15,
                            ),
                            decoration: const InputDecoration(
                              hintText: 'Search',
                              hintStyle: TextStyle(
                                color: Color(0xFF8E9AAF),
                                fontSize: 15,
                              ),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                            onChanged: (value) {
                              setState(() {
                                _searchQuery = value.toLowerCase();
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // "Your chats" Heading
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Your chats',
                style: const TextStyle(
                  color: Color(0xFF8E9AAF),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          // Chat Sessions List
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _firebaseService.getChatSessions(user.uid),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: Color(0xFF5B3689),
                      strokeWidth: 2,
                    ),
                  );
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'Error loading chats',
                      style: const TextStyle(
                        color: Color(0xFFEF4444),
                        fontSize: 14,
                      ),
                    ),
                  );
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          LucideIcons.messageSquare,
                          size: 48,
                          color: Colors.grey.shade300,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'No chats yet',
                          style: TextStyle(
                            color: Color(0xFF8E9AAF),
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final sessions = snapshot.data!.docs;
                
                // Filter out "New Chat" entries - only show actual chat history
                final historySessions = sessions.where((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  final title = (data['title'] ?? 'New Chat').toString().trim();
                  // Exclude empty titles and "New Chat" entries
                  return title.isNotEmpty && 
                         title.toLowerCase() != 'new chat' &&
                         title != 'New Chat';
                }).toList();
                
                // Apply search filter if query exists
                final filteredSessions = _searchQuery.isEmpty
                    ? historySessions
                    : historySessions.where((doc) {
                        final data = doc.data() as Map<String, dynamic>;
                        final title = (data['title'] ?? '').toString().toLowerCase();
                        return title.contains(_searchQuery);
                      }).toList();

                if (filteredSessions.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          LucideIcons.messageSquare,
                          size: 48,
                          color: Colors.grey.shade300,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _searchQuery.isEmpty
                              ? 'No chat history yet'
                              : 'No chats found',
                          style: const TextStyle(
                            color: Color(0xFF8E9AAF),
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: filteredSessions.length,
                  itemBuilder: (context, index) {
                    final session = filteredSessions[index];
                    final data = session.data() as Map<String, dynamic>;
                    final title = data['title'] ?? '';
                    final isCurrent = data['isCurrent'] ?? false;

                    return InkWell(
                      onTap: () {
                        Navigator.pop(context);
                        _loadSession(session.id);
                      },
                      onLongPress: () => _showDeleteChatDialog(
                        context,
                        session.id,
                        title.toString().isEmpty ? 'this chat' : title,
                        user.uid,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: Colors.grey.shade200,
                              width: 0.5,
                            ),
                          ),
                        ),
                        child: Text(
                          title,
                          style: TextStyle(
                            color: isCurrent
                                ? const Color(0xFF5B3689)
                                : const Color(0xFF0F172A),
                            fontSize: 15,
                            fontWeight: isCurrent
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          // User Profile Section at Bottom
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: Colors.grey.shade200,
                  width: 0.5,
                ),
              ),
            ),
            child: Row(
              children: [
                if (user.photoURL != null)
                  CircleAvatar(
                    radius: 20,
                    backgroundImage: NetworkImage(user.photoURL!),
                  )
                else
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: const Color(0xFFF1F5F9),
                    child: Text(
                      user.displayName?.isNotEmpty == true
                          ? user.displayName![0].toUpperCase()
                          : user.email?.isNotEmpty == true
                              ? user.email![0].toUpperCase()
                              : 'U',
                      style: const TextStyle(
                        fontSize: 16,
                        color: Color(0xFF8E9AAF),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    user.displayName ?? 'User',
                    style: const TextStyle(
                      color: Color(0xFF0F172A),
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          // Logout Section
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: Colors.grey.shade200,
                  width: 0.5,
                ),
              ),
            ),
            child: InkWell(
              onTap: () async {
                Navigator.pop(context);
                await _authService.signOut();
                if (mounted) {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (context) => const LoginScreen()),
                  );
                }
              },
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.logOut,
                    color: Color(0xFFEF4444),
                    size: 18,
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Logout',
                    style: TextStyle(
                      color: Color(0xFFEF4444),
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Bottom spacing
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Future<void> _showDeleteChatDialog(
    BuildContext context,
    String sessionId,
    String title,
    String userId,
  ) async {
    final displayTitle = title.length > 40 ? '${title.substring(0, 40)}...' : title;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete chat?'),
        content: Text(
          'Are you sure you want to delete "$displayTitle"? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFEF4444),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _firebaseService.deleteChatSession(userId, sessionId);
      if (!mounted) return;
      if (sessionId == _currentSessionId) {
        await _startNewChat();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete chat: $e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  Future<void> _loadSession(String sessionId) async {
    final user = _authService.currentUser;
    if (user == null) return;

    setState(() {
      _currentSessionId = sessionId;
      _messages.clear();
      _isFirstMessage = false;
    });

    _loadCurrentSessionMessages();
  }

  Future<void> _startNewChat() async {
    final user = _authService.currentUser;
    if (user == null) return;

    _currentSessionId = await _firebaseService.startNewSession(user.uid);
    setState(() {
      _messages.clear();
      _isFirstMessage = true;
    });
    _loadCurrentSessionMessages();
  }
}
