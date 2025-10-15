import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// --- Data models -----------------------------------------------------------

enum QAType { text, number, choice, date }

class QAItem {
  final String id;
  final String question;
  final QAType type;
  final List<String> options; // used for choice type
  final String? hint;

  const QAItem({
    required this.id,
    required this.question,
    required this.type,
    this.options = const [],
    this.hint,
  });
}

enum Sender { bot, user }

class ChatMessage {
  final Sender from;
  final String text;
  final DateTime at;

  ChatMessage({required this.from, required this.text, DateTime? at})
    : at = at ?? DateTime.now();
}

/// --- Controller ------------------------------------------------------------

class QAController extends GetxController {
  /// Configure your flow here
  final questions = <QAItem>[
    const QAItem(
      id: 'name',
      question: "Hey! What's your name?",
      type: QAType.text,
      hint: "Type your name",
    ),
    const QAItem(
      id: 'age',
      question: "Nice to meet you. How old are you?",
      type: QAType.number,
      hint: "Enter a number",
    ),
    const QAItem(
      id: 'role',
      question: "What are you working as?",
      type: QAType.choice,
      options: ["Student", "Engineer", "Designer", "Manager", "Other"],
    ),
    const QAItem(
      id: 'goal',
      question:
          "What do you want this app to help you with? (one line is fine)",
      type: QAType.text,
      hint: "e.g., manage tasks, track habits, etc.",
    ),
  ];

  /// Reactive state
  final messages = <ChatMessage>[].obs;
  final isTyping = false.obs;
  final inputText = ''.obs;
  final currentIndex = (-1).obs; // <--- reactive now
  final Map<String, String> answers = {}; // id -> answer
  final pageController = ScrollController();

  @override
  void onInit() {
    super.onInit();
    start();
  }

  void start() async {
    messages.clear();
    answers.clear();
    currentIndex.value = -1;
    await _botSay("Hello 👋");
    await _askNext();
  }

  Future<void> _botSay(String text) async {
    isTyping.value = true;
    final delayMs = (text.length * 25).clamp(400, 1500);
    await Future.delayed(Duration(milliseconds: delayMs));
    messages.add(ChatMessage(from: Sender.bot, text: text));
    isTyping.value = false;
    _scrollToBottom();
  }

  Future<void> _askNext() async {
    if (currentIndex.value + 1 >= questions.length) {
      currentIndex.value = questions.length; // “done”
      await _botSay("All set! 🎉 Thanks for the info.");
      final summary = answers.entries
          .map((e) => "• ${e.key}: ${e.value}")
          .join("\n");
      await _botSay("Summary:\n$summary");
      await _botSay("Type anything to restart, or use the ↺ button.");
      return;
    }
    currentIndex.value++;
    final q = questions[currentIndex.value];
    await _botSay(q.question);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (pageController.hasClients) {
        pageController.animateTo(
          pageController.position.maxScrollExtent + 100,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// Handle quick replies (choices)
  Future<void> choose(String option) async {
    if (!_canAnswer) return;
    final q = questions[currentIndex.value];
    _saveUserAnswer(q, option);
    await _askNext();
  }

  /// Handle send from text field
  Future<void> send(String text) async {
    if (text.trim().isEmpty) return;

    // If finished, restart
    if (currentIndex.value >= questions.length) {
      messages.add(ChatMessage(from: Sender.user, text: text.trim()));
      _scrollToBottom();
      start();
      return;
    }

    if (!_canAnswer) return;

    final q = questions[currentIndex.value];
    final value = text.trim();

    // Simple validation by type
    if (q.type == QAType.number && int.tryParse(value) == null) {
      await _botSay("Please enter a valid number 🔢");
      return;
    }

    _saveUserAnswer(q, value);
    inputText.value = '';
    await _askNext();
  }

  bool get _canAnswer =>
      currentIndex.value >= 0 &&
      currentIndex.value < questions.length &&
      !isTyping.value;

  void _saveUserAnswer(QAItem q, String value) {
    messages.add(ChatMessage(from: Sender.user, text: value));
    answers[q.id] = value;
    _scrollToBottom();
  }

  bool get canGoBack =>
      currentIndex.value > 0 && currentIndex.value < questions.length;

  /// Go back one step (keeps prior answers)
  Future<void> goBack() async {
    if (!canGoBack) return;
    currentIndex.value--;
    await _botSay("No problem—let's change that.");
    final q = questions[currentIndex.value];
    await _botSay(q.question);
  }

  /// For exporting, consider sending this map to your backend.
  Map<String, dynamic> toJson() => {
    'answers': answers,
    'completed': currentIndex.value >= questions.length,
    'timestamp': DateTime.now().toIso8601String(),
  };

  // Helpers for cleaner Obx use
  QAItem? get currentQuestion =>
      (currentIndex.value >= 0 && currentIndex.value < questions.length)
      ? questions[currentIndex.value]
      : null;

  bool get isCurrentChoice => currentQuestion?.type == QAType.choice;
}

/// --- UI --------------------------------------------------------------------

void main() {
  runApp(const QAApp());
}

class QAApp extends StatelessWidget {
  const QAApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Q&A Chat (GetX)',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFFec4899),
        brightness: Brightness.light,
        useMaterial3: true,
      ),
      // Bind the controller ONCE here
      initialBinding: BindingsBuilder(() {
        Get.put(QAController(), permanent: true);
      }),
      home: const ChatScreen(),
    );
  }
}

class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<QAController>();
    final textController = TextEditingController();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Onboarding Assistant"),
        actions: [
          IconButton(
            tooltip: "Restart",
            onPressed: () => c.start(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Obx(() {
              final items = c.messages;
              final typing = c.isTyping.value;
              return ListView.builder(
                controller: c.pageController,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                itemCount: items.length + (typing ? 1 : 0),
                itemBuilder: (context, index) {
                  final isTypingRow = typing && index == items.length;
                  if (isTypingRow) return const _TypingBubble();
                  final m = items[index];
                  return Align(
                    alignment: m.from == Sender.user
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: _Bubble(text: m.text, from: m.from),
                  );
                },
              );
            }),
          ),

          /// Quick replies (only for choice-type question)
          Obx(() {
            final q = c.currentQuestion;
            if (q == null || q.type != QAType.choice) {
              return const SizedBox.shrink();
            }
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: q.options
                    .map(
                      (o) => ActionChip(
                        label: Text(o),
                        onPressed: () => c.choose(o),
                      ),
                    )
                    .toList(),
              ),
            );
          }),

          // Input
          SafeArea(
            top: false,
            child: Obx(() {
              final isChoice = c.isCurrentChoice;

              return Row(
                children: [
                  IconButton(
                    tooltip: "Back",
                    onPressed: c.canGoBack ? c.goBack : null,
                    icon: const Icon(Icons.arrow_back),
                  ),
                  Expanded(
                    child: IgnorePointer(
                      ignoring: isChoice,
                      child: TextField(
                        controller: textController,
                        onChanged: (t) => c.inputText.value = t,
                        onSubmitted: (t) {
                          c.send(t);
                          textController.clear();
                        },
                        decoration: InputDecoration(
                          hintText: _hintFor(c),
                          border: const OutlineInputBorder(),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () {
                      c.send(textController.text);
                      textController.clear();
                    },
                    icon: const Icon(Icons.send),
                    label: const Text("Send"),
                  ),
                  const SizedBox(width: 8),
                ],
              );
            }),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  String _hintFor(QAController c) {
    final idx = c.currentIndex.value;
    if (idx >= 0 && idx < c.questions.length) {
      final q = c.questions[idx];
      if (q.type == QAType.choice) return "Choose an option above";
      return q.hint ?? "Type your answer";
    }
    if (idx >= c.questions.length) {
      return "Type anything to restart";
    }
    return "Say hi to start";
  }
}

class _Bubble extends StatelessWidget {
  final String text;
  final Sender from;

  const _Bubble({required this.text, required this.from});

  @override
  Widget build(BuildContext context) {
    final isUser = from == Sender.user;
    final bg = isUser
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.surfaceContainerHighest;
    final fg = isUser
        ? Theme.of(context).colorScheme.onPrimary
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      constraints: const BoxConstraints(maxWidth: 320),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(14),
          topRight: const Radius.circular(14),
          bottomLeft: Radius.circular(isUser ? 14 : 2),
          bottomRight: Radius.circular(isUser ? 2 : 14),
        ),
      ),
      child: Text(text, style: TextStyle(color: fg, fontSize: 15)),
    );
  }
}

class _TypingBubble extends StatefulWidget {
  const _TypingBubble();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).colorScheme.surfaceContainerHighest;
    final fg = Theme.of(context).colorScheme.onSurfaceVariant;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(14),
            topRight: Radius.circular(14),
            bottomRight: Radius.circular(14),
            bottomLeft: Radius.circular(2),
          ),
        ),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            double dot(int i) => 0.3 + 0.7 * ((t + i / 3) % 1.0);
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(
                3,
                (i) => Padding(
                  padding: EdgeInsets.only(right: i == 2 ? 0 : 6),
                  child: Opacity(
                    opacity: [dot(0), dot(1), dot(2)][i].clamp(0.3, 1.0),
                    child: Icon(Icons.circle, size: 8, color: fg),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
