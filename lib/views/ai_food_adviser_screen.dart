import 'package:flutter/material.dart';

class AiFoodAdviserScreen extends StatefulWidget {
  const AiFoodAdviserScreen({super.key});

  @override
  State<AiFoodAdviserScreen> createState() => _AiFoodAdviserScreenState();
}

class _AiFoodAdviserScreenState extends State<AiFoodAdviserScreen> {
  final TextEditingController _messageController = TextEditingController();

  // 模擬對話紀錄，方便未來串接真實資料
  final List<Map<String, dynamic>> _messages = [
    {
      "text":
          "Hello! I want to try Taiwanese breakfast, but I am allergic to peanuts. What should I avoid?",
      "isUser": true,
    },
    {
      "text":
          "Hi there! You should definitely avoid 'Shao Bing with Peanut Butter' (花生醬燒餅). Also, be cautious with some rice milk (米漿) as it often contains roasted peanuts. Stick to pure soy milk (豆漿) for safety!",
      "isUser": false,
    },
  ];

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  // 發送訊息的模擬方法
  void _handleSendMessage() {
    if (_messageController.text.trim().isEmpty) return;
    setState(() {
      _messages.add({"text": _messageController.text.trim(), "isUser": true});
      _messageController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        left: 24.0,
        right: 24.0,
        top: 16.0,
        bottom: 24.0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 頂部大標題
          const Text(
            'AI Food Adviser',
            style: TextStyle(
              fontFamily: 'Lexend Deca',
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: Color(0xFF24252C),
            ),
          ),
          const SizedBox(height: 8),

          // 副標題說明文字
          const Text(
            'Your personal culinary translator. Ask any questions about Taiwanese dishes or ingredients safely.',
            style: TextStyle(
              fontFamily: 'Lexend Deca',
              fontSize: 14,
              color: Color(0xFF6E6A7C),
            ),
          ),
          const SizedBox(height: 20),

          // 核心對話框容器
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: const Color(0xFFC7B3FF).withValues(alpha: 0.5),
                ),
              ),
              child: Column(
                children: [
                  // 對話訊息捲動清單
                  Expanded(
                    child: ListView.builder(
                      itemCount: _messages.length,
                      itemBuilder: (context, index) {
                        final msg = _messages[index];
                        return _buildChatBubble(
                          msg['text'],
                          isUser: msg['isUser'],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 底部文字輸入與發送區
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(30),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _messageController,
                            style: const TextStyle(
                              fontFamily: 'Lexend Deca',
                              fontSize: 14,
                            ),
                            decoration: const InputDecoration(
                              border: InputBorder.none,
                              hintText:
                                  'Type ingredients or ask about menus...',
                              hintStyle: TextStyle(
                                color: Colors.grey,
                                fontSize: 14,
                              ),
                            ),
                            onSubmitted: (_) => _handleSendMessage(),
                          ),
                        ),
                        GestureDetector(
                          onTap: _handleSendMessage,
                          child: const Icon(
                            Icons.send_rounded,
                            color: Color(0xFF5F33E1),
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 精緻聊天氣泡 Widget
  Widget _buildChatBubble(String text, {required bool isUser}) {
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isUser ? const Color(0xFF5F33E1) : const Color(0xFFEBE5FF),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: isUser ? const Radius.circular(16) : Radius.zero,
            bottomRight: isUser ? Radius.zero : const Radius.circular(16),
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontFamily: 'Lexend Deca',
            color: isUser ? Colors.white : const Color(0xFF24252C),
            fontSize: 14,
            height: 1.3,
          ),
        ),
      ),
    );
  }
}
