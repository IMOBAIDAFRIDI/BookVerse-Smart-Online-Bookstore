import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/app_exception.dart';
import '../../core/services/firebase_providers.dart';
import 'avatar.dart';

// ---------------------------------------------------------------------------
// Data. Reads go straight to Firestore (rules restrict them to the member);
// every write goes through a Cloud Function that checks friendship, blocks,
// membership, length and rate limits.
// ---------------------------------------------------------------------------
String pairId(String a, String b) => a.compareTo(b) < 0 ? '${a}_$b' : '${b}_$a';

final myProfileProvider = StreamProvider<Map<String, dynamic>?>((ref) {
  final u = ref.watch(currentUserProvider);
  if (u == null) return Stream.value(null);
  return ref.watch(firestoreProvider).doc('publicProfiles/${u.uid}').snapshots().map((d) => d.exists ? d.data() : null);
});

final profileProvider = StreamProvider.family<Map<String, dynamic>?, String>((ref, uid) =>
    ref.watch(firestoreProvider).doc('publicProfiles/$uid').snapshots().map((d) => d.exists ? d.data() : null));

final friendshipsProvider = StreamProvider<List<Map<String, dynamic>>>((ref) {
  final u = ref.watch(currentUserProvider);
  if (u == null) return Stream.value(const []);
  return ref.watch(firestoreProvider).collection('friendships').where('users', arrayContains: u.uid).orderBy('created_at', descending: true).snapshots()
      .map((s) => s.docs.map(docData).toList());
});

final chatsProvider = StreamProvider<List<Map<String, dynamic>>>((ref) {
  final u = ref.watch(currentUserProvider);
  if (u == null) return Stream.value(const []);
  return ref.watch(firestoreProvider).collection('chats').where('members', arrayContains: u.uid).orderBy('updated_at', descending: true).snapshots()
      .map((s) => s.docs.map(docData).toList());
});

final unreadChatsProvider = Provider<int>((ref) {
  final me = ref.watch(currentUserProvider)?.uid;
  return (ref.watch(chatsProvider).value ?? const []).fold<int>(0, (n, c) => n + (((c['unread'] as Map?)?[me] as num?)?.toInt() ?? 0));
});

final publicClubsProvider = StreamProvider<List<Map<String, dynamic>>>((ref) => ref.watch(firestoreProvider).collection('clubs')
    .where('hidden', isEqualTo: false).where('is_public', isEqualTo: true).orderBy('created_at', descending: true).limit(50).snapshots()
    .map((s) => s.docs.map(docData).toList()));

Future<dynamic> _call(WidgetRef ref, String name, Map<String, dynamic> data) => callFn(ref.read(functionsProvider), name, data);

Future<bool> _run(BuildContext context, Future<void> Function() f, {String? done}) async {
  try {
    await f();
    if (done != null && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    return true;
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message)));
    return false;
  }
}

Widget _signInFirst(BuildContext context, String what) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.people_alt_rounded, size: 56),
          const SizedBox(height: 12),
          Text('Sign in to use $what', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => context.push('/login'), child: const Text('Sign in')),
        ]),
      ),
    );

/// Shown before any social screen until the reader has a public profile.
class _NeedsProfile extends ConsumerWidget {
  const _NeedsProfile({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(myProfileProvider);
    return p.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text(AppException.from(e).message)),
      data: (d) => d != null ? child : Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const AvatarView(AvatarSpec(), size: 96),
            const SizedBox(height: 12),
            Text('Create your reader profile', style: Theme.of(context).textTheme.titleLarge),
            const Padding(padding: EdgeInsets.all(8), child: Text('Pick a username and avatar so friends can find you. Your email and orders stay private.', textAlign: TextAlign.center)),
            FilledButton.icon(onPressed: () => context.push('/profile/avatar'), icon: const Icon(Icons.face_rounded), label: const Text('Set up profile')),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Avatar & public profile editor  (/profile/avatar)
// ---------------------------------------------------------------------------
class AvatarEditorScreen extends ConsumerStatefulWidget {
  const AvatarEditorScreen({super.key});
  @override
  ConsumerState<AvatarEditorScreen> createState() => _AvatarEditorState();
}

class _AvatarEditorState extends ConsumerState<AvatarEditorScreen> {
  AvatarSpec _spec = const AvatarSpec();
  final _name = TextEditingController(), _handle = TextEditingController(), _bio = TextEditingController();
  bool _visible = true, _loaded = false, _busy = false;

  static const _labels = {'body': 'Character', 'skin': 'Skin / colour', 'hair': 'Hair & headwear', 'outfit': 'Outfit', 'color': 'Outfit colour', 'accessory': 'Accessory'};

  @override
  void dispose() {
    _name.dispose();
    _handle.dispose();
    _bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(currentUserProvider) == null) return Scaffold(appBar: AppBar(), body: _signInFirst(context, 'your avatar'));
    final p = ref.watch(myProfileProvider);
    if (!_loaded && p.hasValue) {
      final d = p.value;
      _loaded = true;
      if (d != null) {
        _spec = AvatarSpec.fromMap(d['avatar'] as Map?);
        _name.text = d['display_name'] ?? '';
        _handle.text = d['handle'] ?? '';
        _bio.text = d['bio'] ?? '';
        _visible = d['visible'] != false;
      }
    }
    final wide = MediaQuery.sizeOf(context).width > 760;
    final preview = Column(children: [
      AvatarView(_spec, size: wide ? 220 : 150),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () {
          final r = DateTime.now().microsecond;
          var s = _spec;
          var i = 0;
          for (final e in AvatarSpec.options.entries) {
            s = s.copyWith(e.key, e.value[(r ~/ (i + 1) + i * 7) % e.value.length]);
            i++;
          }
          setState(() => _spec = s);
        },
        icon: const Icon(Icons.casino_rounded),
        label: const Text('Surprise me'),
      ),
    ]);
    final form = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final e in AvatarSpec.options.entries) ...[
        Padding(padding: const EdgeInsets.only(top: 12, bottom: 6), child: Text(_labels[e.key]!, style: Theme.of(context).textTheme.titleSmall)),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final v in e.value)
            v.startsWith('#')
                ? Semantics(
                    button: true,
                    selected: _spec.get(e.key) == v,
                    label: '${_labels[e.key]} $v',
                    child: InkWell(
                      onTap: () => setState(() => _spec = _spec.copyWith(e.key, v)),
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 34, height: 34,
                        decoration: BoxDecoration(color: hexColor(v), shape: BoxShape.circle,
                            border: Border.all(width: _spec.get(e.key) == v ? 3 : 1, color: _spec.get(e.key) == v ? Theme.of(context).colorScheme.primary : Colors.black26)),
                      ),
                    ),
                  )
                : ChoiceChip(label: Text(v), selected: _spec.get(e.key) == v, onSelected: (_) => setState(() => _spec = _spec.copyWith(e.key, v))),
        ]),
      ],
      const SizedBox(height: 20),
      TextField(controller: _name, maxLength: 40, decoration: const InputDecoration(labelText: 'Display name')),
      TextField(controller: _handle, maxLength: 20, decoration: const InputDecoration(labelText: 'Username', prefixText: '@', helperText: '3–20 letters, numbers or _')),
      TextField(controller: _bio, maxLength: 160, maxLines: 2, decoration: const InputDecoration(labelText: 'Short bio (optional)')),
      SwitchListTile(value: _visible, onChanged: (v) => setState(() => _visible = v), title: const Text('Let other readers find me'), contentPadding: EdgeInsets.zero),
      const SizedBox(height: 8),
      FilledButton.icon(
        onPressed: _busy
            ? null
            : () async {
                setState(() => _busy = true);
                final ok = await _run(context, () => _call(ref, 'socialSaveProfile', {
                      'avatar': _spec.toMap(), 'visible': _visible, 'bio': _bio.text.trim(),
                      if (_name.text.trim().isNotEmpty) 'display_name': _name.text.trim(),
                      if (_handle.text.trim().isNotEmpty) 'handle': _handle.text.trim().toLowerCase(),
                    }), done: 'Profile saved');
                if (mounted) setState(() => _busy = false);
                if (ok && context.mounted && context.canPop()) context.pop();
              },
        icon: const Icon(Icons.check_rounded),
        label: const Text('Save'),
      ),
    ]);
    return Scaffold(
      appBar: AppBar(title: const Text('Avatar & reader profile')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [preview, const SizedBox(width: 32), Expanded(child: form)])
                : Column(children: [preview, form]),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Friends & chats hub  (/friends)
// ---------------------------------------------------------------------------
class FriendsScreen extends ConsumerWidget {
  const FriendsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Friends'),
          actions: [
            IconButton(tooltip: 'Book clubs', onPressed: () => context.push('/clubs'), icon: const Icon(Icons.groups_rounded)),
            IconButton(tooltip: 'Avatar & profile', onPressed: () => context.push('/profile/avatar'), icon: const Icon(Icons.face_rounded)),
          ],
          bottom: const TabBar(tabs: [Tab(text: 'Chats'), Tab(text: 'Friends'), Tab(text: 'Find readers')]),
        ),
        body: me == null
            ? _signInFirst(context, 'friends and chat')
            : _NeedsProfile(child: TabBarView(children: [_ChatsTab(me.uid), _FriendsTab(me.uid), const _FindTab()])),
      ),
    );
  }
}

class _PersonTile extends ConsumerWidget {
  const _PersonTile(this.uid, {this.subtitle, this.trailing, this.onTap});
  final String uid;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider(uid)).value;
    return ListTile(
      leading: AvatarView(AvatarSpec.fromMap(p?['avatar'] as Map?), size: 44),
      title: Text(p?['display_name'] ?? 'Reader'),
      subtitle: Text(subtitle ?? '@${p?['handle'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: trailing,
      onTap: onTap,
    );
  }
}

class _ChatsTab extends ConsumerWidget {
  const _ChatsTab(this.me);
  final String me;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chats = ref.watch(chatsProvider).value ?? const [];
    if (chats.isEmpty) return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No chats yet. Add a friend and say hello – you can share books too.', textAlign: TextAlign.center)));
    return ListView(children: [
      for (final c in chats)
        Builder(builder: (context) {
          final other = (c['members'] as List).firstWhere((m) => m != me, orElse: () => me) as String;
          final unread = ((c['unread'] as Map?)?[me] as num?)?.toInt() ?? 0;
          return _PersonTile(other,
              subtitle: '${c['last_from'] == me ? 'You: ' : ''}${c['last_text'] ?? ''}',
              trailing: unread > 0 ? Badge(label: Text('$unread')) : null,
              onTap: () => context.push('/chat/$other'));
        }),
    ]);
  }
}

class _FriendsTab extends ConsumerWidget {
  const _FriendsTab(this.me);
  final String me;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(friendshipsProvider).value ?? const [];
    String other(Map f) => (f['users'] as List).firstWhere((u) => u != me) as String;
    final incoming = all.where((f) => f['status'] == 'pending' && f['requested_by'] != me).toList();
    final outgoing = all.where((f) => f['status'] == 'pending' && f['requested_by'] == me).toList();
    final friends = all.where((f) => f['status'] == 'accepted').toList();
    Future<void> respond(String uid, String action) => _run(context, () => _call(ref, 'socialFriendRespond', {'uid': uid, 'action': action}));
    return ListView(children: [
      if (incoming.isNotEmpty) const ListTile(title: Text('Requests'), dense: true),
      for (final f in incoming)
        _PersonTile(other(f), trailing: Wrap(children: [
          IconButton(tooltip: 'Accept', onPressed: () => respond(other(f), 'accept'), icon: const Icon(Icons.check_circle_rounded, color: Colors.green)),
          IconButton(tooltip: 'Decline', onPressed: () => respond(other(f), 'decline'), icon: const Icon(Icons.cancel_rounded)),
        ])),
      ListTile(title: Text('Friends (${friends.length})'), dense: true),
      if (friends.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Find readers by username in the third tab.')),
      for (final f in friends)
        _PersonTile(other(f),
            onTap: () => context.push('/chat/${other(f)}'),
            trailing: PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'remove') await respond(other(f), 'remove');
                if (v == 'block' && context.mounted) await _run(context, () => _call(ref, 'socialBlock', {'uid': other(f)}), done: 'Blocked');
                if (v == 'report' && context.mounted) await _run(context, () => _call(ref, 'socialReport', {'kind': 'user', 'target': other(f)}), done: 'Thanks – our team will review it');
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'remove', child: Text('Remove friend')),
                PopupMenuItem(value: 'block', child: Text('Block')),
                PopupMenuItem(value: 'report', child: Text('Report')),
              ],
            )),
      if (outgoing.isNotEmpty) const ListTile(title: Text('Sent requests'), dense: true),
      for (final f in outgoing) _PersonTile(other(f), trailing: TextButton(onPressed: () => respond(other(f), 'cancel'), child: const Text('Cancel'))),
    ]);
  }
}

class _FindTab extends ConsumerStatefulWidget {
  const _FindTab();
  @override
  ConsumerState<_FindTab> createState() => _FindTabState();
}

class _FindTabState extends ConsumerState<_FindTab> {
  final _q = TextEditingController();
  List<Map<String, dynamic>> _people = const [];
  bool _busy = false;
  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_q.text.trim().length < 2) return;
    setState(() => _busy = true);
    await _run(context, () async {
      final r = Map<String, dynamic>.from(await _call(ref, 'socialFindPeople', {'q': _q.text.trim()}) as Map);
      _people = [for (final p in r['people'] as List) Map<String, dynamic>.from(p as Map)];
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(12), children: [
        TextField(
          controller: _q,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          decoration: InputDecoration(prefixIcon: const Icon(Icons.alternate_email_rounded), labelText: 'Username', suffixIcon: IconButton(onPressed: _search, icon: const Icon(Icons.search_rounded))),
        ),
        if (_busy) const LinearProgressIndicator(),
        for (final p in _people)
          ListTile(
            leading: AvatarView(AvatarSpec.fromMap(p['avatar'] as Map?), size: 44),
            title: Text(p['display_name'] ?? 'Reader'),
            subtitle: Text('@${p['handle']}'),
            trailing: FilledButton.tonal(
              onPressed: () => _run(context, () => _call(ref, 'socialFriendRequest', {'uid': p['uid']}), done: 'Friend request sent'),
              child: const Text('Add friend'),
            ),
          ),
      ]);
}

// ---------------------------------------------------------------------------
// 1-to-1 chat  (/chat/:uid)
// ---------------------------------------------------------------------------
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.otherUid});
  final String otherUid;
  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();
  bool _sending = false;
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty || _sending) return;
    setState(() => _sending = true);
    if (await _run(context, () => _call(ref, 'socialSendMessage', {'uid': widget.otherUid, 'text': t}))) _text.clear();
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    if (me == null) return Scaffold(appBar: AppBar(), body: _signInFirst(context, 'chat'));
    final id = pairId(me.uid, widget.otherUid);
    final other = ref.watch(profileProvider(widget.otherUid)).value;
    final msgs = ref.watch(_messagesProvider(id));
    final unread = (((ref.watch(chatsProvider).value ?? const []).where((c) => c['id'] == id).firstOrNull?['unread'] as Map?)?[me.uid] as num?) ?? 0;
    if (unread > 0) _call(ref, 'socialMarkRead', {'chat_id': id}).catchError((_) => null);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(children: [AvatarView(AvatarSpec.fromMap(other?['avatar'] as Map?), size: 36), const SizedBox(width: 10), Expanded(child: Text(other?['display_name'] ?? 'Chat', overflow: TextOverflow.ellipsis))]),
      ),
      body: Column(children: [
        Expanded(
          child: msgs.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('You can chat once you are friends.\n${AppException.from(e).message}', textAlign: TextAlign.center))),
            data: (list) => list.isEmpty
                ? const Center(child: Text('Say hello 👋'))
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final m = list[i];
                      final mine = m['from'] == me.uid;
                      return Align(
                        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 420),
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(color: mine ? cs.primaryContainer : cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            SelectableText(m['text'] ?? ''),
                            if (m['book_id'] != null)
                              TextButton.icon(onPressed: () => context.push('/book/${m['book_id']}'), icon: const Icon(Icons.menu_book_rounded, size: 16), label: const Text('Open shared book')),
                          ]),
                        ),
                      );
                    },
                  ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
            child: Row(children: [
              Expanded(child: TextField(controller: _text, maxLength: 1000, minLines: 1, maxLines: 4, textInputAction: TextInputAction.send, onSubmitted: (_) => _send(), decoration: const InputDecoration(hintText: 'Message', counterText: ''))),
              IconButton.filled(tooltip: 'Send', onPressed: _sending ? null : _send, icon: const Icon(Icons.send_rounded)),
            ]),
          ),
        ),
      ]),
    );
  }
}

final _messagesProvider = StreamProvider.family<List<Map<String, dynamic>>, String>((ref, id) => ref.watch(firestoreProvider)
    .collection('chats/$id/messages').orderBy('created_at', descending: true).limit(200).snapshots().map((s) => s.docs.map(docData).toList()));

// ---------------------------------------------------------------------------
// Book clubs  (/clubs, /clubs/:id)
// ---------------------------------------------------------------------------
class ClubsScreen extends ConsumerWidget {
  const ClubsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);
    final clubs = ref.watch(publicClubsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Book clubs')),
      floatingActionButton: me == null ? null : FloatingActionButton.extended(onPressed: () => _createClub(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('New club')),
      body: me == null
          ? _signInFirst(context, 'book clubs')
          : _NeedsProfile(
              child: clubs.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text(AppException.from(e).message)),
                data: (list) => list.isEmpty
                    ? const Center(child: Text('No clubs yet – start the first one!'))
                    : ListView(padding: const EdgeInsets.all(8), children: [
                        for (final c in list)
                          Card(
                            child: ListTile(
                              leading: const CircleAvatar(child: Icon(Icons.groups_rounded)),
                              title: Text(c['name'] ?? ''),
                              subtitle: Text([if (c['book_title'] != null) '📖 ${c['book_title']}', '${c['members_count'] ?? 1} members', if ((c['description'] ?? '').isNotEmpty) c['description']].join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis),
                              onTap: () => context.push('/clubs/${c['id']}'),
                            ),
                          ),
                      ]),
              ),
            ),
    );
  }

  Future<void> _createClub(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController(), desc = TextEditingController();
    var public = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('New book club'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, maxLength: 60, decoration: const InputDecoration(labelText: 'Club name')),
            TextField(controller: desc, maxLength: 400, maxLines: 3, decoration: const InputDecoration(labelText: 'What will you read / discuss?')),
            SwitchListTile(value: public, onChanged: (v) => set(() => public = v), title: const Text('Anyone can join'), contentPadding: EdgeInsets.zero),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create'))],
        ),
      ),
    );
    if (ok == true && context.mounted) {
      dynamic r;
      if (await _run(context, () async => r = await _call(ref, 'socialCreateClub', {'name': name.text.trim(), 'description': desc.text.trim(), 'is_public': public})) && context.mounted) {
        context.push('/clubs/${(r as Map)['id']}');
      }
    }
  }
}

final _clubProvider = StreamProvider.family<Map<String, dynamic>?, String>((ref, id) =>
    ref.watch(firestoreProvider).doc('clubs/$id').snapshots().map((d) => d.exists ? docData(d) : null));
final _memberProvider = StreamProvider.family<bool, String>((ref, id) {
  final u = ref.watch(currentUserProvider);
  if (u == null) return Stream.value(false);
  return ref.watch(firestoreProvider).doc('clubs/$id/members/${u.uid}').snapshots().map((d) => d.exists);
});
final _postsProvider = StreamProvider.family<List<Map<String, dynamic>>, String>((ref, id) => ref.watch(firestoreProvider)
    .collection('clubs/$id/posts').where('hidden', isEqualTo: false).orderBy('created_at', descending: true).limit(100).snapshots()
    .map((s) => s.docs.map(docData).toList()));

class ClubScreen extends ConsumerStatefulWidget {
  const ClubScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<ClubScreen> createState() => _ClubScreenState();
}

class _ClubScreenState extends ConsumerState<ClubScreen> {
  final _text = TextEditingController();
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    if (me == null) return Scaffold(appBar: AppBar(), body: _signInFirst(context, 'book clubs'));
    final club = ref.watch(_clubProvider(widget.id));
    final member = ref.watch(_memberProvider(widget.id)).value ?? false;
    final c = club.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(c?['name'] ?? 'Book club'),
        actions: [
          if (c != null)
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'leave') await _run(context, () => _call(ref, 'socialJoinClub', {'club_id': widget.id, 'leave': true}));
                if (v == 'report' && context.mounted) await _run(context, () => _call(ref, 'socialReport', {'kind': 'club', 'target': widget.id}), done: 'Thanks – our team will review it');
                if (v == 'delete' && context.mounted && await _run(context, () => _call(ref, 'socialDeleteClub', {'club_id': widget.id})) && context.mounted) context.pop();
              },
              itemBuilder: (_) => [
                if (member && c['owner'] != me.uid) const PopupMenuItem(value: 'leave', child: Text('Leave club')),
                if (c['owner'] == me.uid) const PopupMenuItem(value: 'delete', child: Text('Delete club')),
                const PopupMenuItem(value: 'report', child: Text('Report')),
              ],
            ),
        ],
      ),
      body: club.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const Center(child: Text('This club is private or no longer available.')),
        data: (c) => c == null
            ? const Center(child: Text('Club not found'))
            : Column(children: [
                ListTile(
                  title: Text(c['description']?.toString().isNotEmpty == true ? c['description'] : 'A BookVerse reading club'),
                  subtitle: Text('${c['members_count'] ?? 1} members${c['book_title'] != null ? ' · reading ${c['book_title']}' : ''}'),
                  trailing: member ? const Chip(label: Text('Member')) : FilledButton(onPressed: () => _run(context, () => _call(ref, 'socialJoinClub', {'club_id': widget.id}), done: 'Welcome to the club!'), child: const Text('Join')),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ref.watch(_postsProvider(widget.id)).when(
                        loading: () => const Center(child: CircularProgressIndicator()),
                        error: (e, _) => Center(child: Text(AppException.from(e).message)),
                        data: (posts) => posts.isEmpty
                            ? const Center(child: Text('No posts yet.'))
                            : ListView.builder(
                                reverse: true,
                                itemCount: posts.length,
                                itemBuilder: (_, i) {
                                  final p = posts[i];
                                  final av = ref.watch(profileProvider(p['from'] as String)).value;
                                  return ListTile(
                                    leading: AvatarView(AvatarSpec.fromMap(av?['avatar'] as Map?), size: 40),
                                    title: Text(p['from_name'] ?? 'Reader', style: Theme.of(context).textTheme.labelLarge),
                                    subtitle: SelectableText(p['text'] ?? ''),
                                    trailing: p['from'] == me.uid
                                        ? null
                                        : IconButton(tooltip: 'Report post', icon: const Icon(Icons.flag_outlined, size: 18), onPressed: () => _run(context, () => _call(ref, 'socialReport', {'kind': 'post', 'target': 'clubs/${widget.id}/posts/${p['id']}'}), done: 'Reported')),
                                  );
                                },
                              ),
                      ),
                ),
                if (member)
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
                      child: Row(children: [
                        Expanded(child: TextField(controller: _text, maxLength: 2000, minLines: 1, maxLines: 4, decoration: const InputDecoration(hintText: 'Share a thought with the club', counterText: ''))),
                        IconButton.filled(
                          tooltip: 'Post',
                          onPressed: () async {
                            if (_text.text.trim().isEmpty) return;
                            if (await _run(context, () => _call(ref, 'socialClubPost', {'club_id': widget.id, 'text': _text.text.trim()}))) _text.clear();
                          },
                          icon: const Icon(Icons.send_rounded),
                        ),
                      ]),
                    ),
                  ),
              ]),
      ),
    );
  }
}

/// Share a book with a friend from the book page.
Future<void> shareBookWithFriend(BuildContext context, WidgetRef ref, {required String bookId, required String title}) async {
  final me = ref.read(currentUserProvider);
  if (me == null) {
    context.push('/login');
    return;
  }
  final friends = (await ref.read(firestoreProvider).collection('friendships').where('users', arrayContains: me.uid).get())
      .docs.where((d) => d.data()['status'] == 'accepted').map((d) => (d.data()['users'] as List).firstWhere((u) => u != me.uid) as String).toList();
  if (!context.mounted) return;
  if (friends.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: const Text('Add friends first to share books with them.'), action: SnackBarAction(label: 'Find', onPressed: () => context.push('/friends'))));
    return;
  }
  final to = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => ListView(shrinkWrap: true, children: [
      const ListTile(title: Text('Send to a friend')),
      for (final f in friends) _PersonTile(f, onTap: () => Navigator.pop(ctx, f)),
    ]),
  );
  if (to != null && context.mounted) {
    await _run(context, () => _call(ref, 'socialSendMessage', {'uid': to, 'text': 'Check out "$title" 📖', 'book_id': bookId}), done: 'Sent');
  }
}
