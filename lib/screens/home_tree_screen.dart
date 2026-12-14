import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart';
import '../models/tree_models.dart';
import '../services/photo_service.dart';
import '../services/print_service.dart';
import '../widgets/tree_canvas_painter.dart';

class HomeTreeScreen extends StatefulWidget {
  const HomeTreeScreen({super.key});

  @override
  State<HomeTreeScreen> createState() => _HomeTreeScreenState();
}

class _HomeTreeScreenState extends State<HomeTreeScreen> {
  List<FamilyTree> _trees = [];
  FamilyTree? _activeTree;
  List<Person> _people = [];
  List<TreeRelationship> _relationships = [];
  List> _pendingRequests = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadTrees();
  }

  Future<void> _loadTrees() async {
    setState(() => _loading = true);
    final res = await supabase.from('family_trees').select();
    final trees = (res as List).map((e) => FamilyTree.fromJson(e)).toList();
    setState(() {
      _trees = trees;
      if (trees.isNotEmpty) {
        _activeTree = _activeTree != null &&
                trees.any((t) => t.id == _activeTree!.id)
            ? trees.firstWhere((t) => t.id == _activeTree!.id)
            : trees.first;
      } else {
        _activeTree = null;
      }
      _loading = false;
    });
    if (_activeTree != null) {
      await _loadTreeData(_activeTree!.id);
    }
  }

  Future<void> _loadTreeData(String treeId) async {
    final pRes = await supabase
        .from('people')
        .select()
        .eq('tree_id', treeId)
        .order('generation_level', ascending: true)
        .order('created_at', ascending: true);
    final rRes = await supabase
        .from('relationships')
        .select()
        .eq('tree_id', treeId);
    final reqRes = await supabase
        .from('join_requests')
        .select()
        .eq('tree_id', treeId)
        .eq('status', 'pending');

    setState(() {
      _people = (pRes as List).map((e) => Person.fromJson(e)).toList();
      _relationships =
          (rRes as List).map((e) => TreeRelationship.fromJson(e)).toList();
      _pendingRequests = List>.from(reqRes);
    });
  }

  Future<void> _showAccountSheet() async {
    final email = supabase.auth.currentUser?.email ?? 'Signed in user';
    await showCupertinoModalPopup(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: const Text('Account & Privacy'),
        message: Text(email),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () async {
              Navigator.pop(ctx);
              await supabase.auth.signOut();
            },
            child: const Text('Sign Out'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.pop(ctx);
              _confirmDeleteAccount();
            },
            child: const Text('Delete Account & All Data'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('Delete Account?'),
        content: const Text(
          'This permanently deletes your login and any family trees you created. This action cannot be undone.',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await supabase.rpc('delete_own_account');
      await supabase.auth.signOut();
    }
  }

  Future<void> _showCreateOrJoinTreeDialog() async {
    final surnameSearchCtrl = TextEditingController();
    final relationNoteCtrl = TextEditingController();
    final treeNameCtrl = TextEditingController();
    final primarySurnameCtrl = TextEditingController();
    final creatorNameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();

    List> matchingTrees = [];
    bool searching = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Join or Start a Family Tree',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),

                // 1. Search by Surname
                const Text(
                  '1. Find Existing Family Tree by Surname',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: surnameSearchCtrl,
                        decoration: const InputDecoration(
                          hintText: 'Enter surname (e.g. Grak, Sharma, Patel)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    CupertinoButton.filled(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      onPressed: searching
                          ? null
                          : () async {
                              if (surnameSearchCtrl.text.trim().isEmpty) return;
                              setModalState(() => searching = true);
                              final res = await supabase.rpc(
                                'search_trees_by_surname',
                                params: {
                                  'search_surname':
                                      surnameSearchCtrl.text.trim()
                                },
                              );
                              setModalState(() {
                                matchingTrees =
                                    List>.from(res);
                                searching = false;
                              });
                            },
                      child: const Text('Search'),
                    ),
                  ],
                ),
                if (matchingTrees.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ...matchingTrees.map((t) => Card(
                        color: const Color(0xFF007AFF).withValues(alpha: 0.08),
                        child: ListTile(
                          title: Text(t['name'] ?? 'Family Tree',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                              'Started by ${t['creator_name'] ?? 'Family Admin'} •${t['member_count']} members'),
                          trailing: TextButton(
                            onPressed: () async {
                              final user = supabase.auth.currentUser!;
                              await supabase.from('join_requests').upsert({
                                'tree_id': t['id'],
                                'user_id': user.id,
                                'requester_name':
                                    user.email?.split('@').first ?? 'Relative',
                                'requester_email': user.email,
                                'relation_note': relationNoteCtrl.text.trim(),
                              });
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                        'Join request sent! Once approved, you can add your family branch.'),
                                  ),
                                );
                              }
                            },
                            child: const Text('Request Join'),
                          ),
                        ),
                      )),
                ],

                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Divider(),
                ),

                // 2. Join via Invite Code
                const Text(
                  '2. Have an 8-Character Invite Code?',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: codeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          hintText: 'Enter code (instant access)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    CupertinoButton(
                      color: CupertinoColors.systemGrey5,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      onPressed: () async {
                        if (codeCtrl.text.trim().isEmpty) return;
                        await supabase.rpc(
                          'join_tree_by_code',
                          params: {'code': codeCtrl.text.trim()},
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadTrees();
                      },
                      child: const Text('Join',
                          style: TextStyle(color: Colors.black87)),
                    ),
                  ],
                ),

                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Divider(),
                ),

                // 3. Create New Family Tree
                const Text(
                  '3. Start a Brand New Family Tree',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: primarySurnameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Family Surname (so relatives can find you)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: treeNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Tree Title (e.g. Grak Parivaar)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: creatorNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Your Full Name',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                CupertinoButton.filled(
                  onPressed: () async {
                    if (treeNameCtrl.text.trim().isEmpty ||
                        primarySurnameCtrl.text.trim().isEmpty) {
                      return;
                    }
                    final userId = supabase.auth.currentUser!.id;
                    final inserted = await supabase
                        .from('family_trees')
                        .insert({
                          'name': treeNameCtrl.text.trim(),
                          'primary_surname': primarySurnameCtrl.text.trim(),
                          'creator_name': creatorNameCtrl.text.trim().isEmpty
                              ? supabase.auth.currentUser!.email
                              : creatorNameCtrl.text.trim(),
                          'created_by': userId,
                        })
                        .select()
                        .single();
                    await supabase.from('tree_members').insert({
                      'tree_id': inserted['id'],
                      'user_id': userId,
                      'role': 'admin',
                    });
                    if (ctx.mounted) Navigator.pop(ctx);
                    await _loadTrees();
                  },
                  child: const Text('Create Family Tree'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showPersonFormSheet({
    Person? existingPerson,
    Person? relative,
    String? relationType,
  }) async {
    if (_activeTree == null) return;
    final firstCtrl =
        TextEditingController(text: existingPerson?.firstName ?? '');
    final lastCtrl = TextEditingController(
        text: existingPerson?.lastName ?? relative?.lastName ?? '');
    final maidenCtrl =
        TextEditingController(text: existingPerson?.maidenName ?? '');
    final placeCtrl =
        TextEditingController(text: existingPerson?.birthPlace ?? '');
    final bioCtrl = TextEditingController(text: existingPerson?.bio ?? '');
    String? photoUrl = existingPerson?.photoUrl;
    bool uploadingPhoto = false;

    int gen = existingPerson?.generationLevel ?? relative?.generationLevel ?? 0;
    if (existingPerson == null) {
      if (relationType == 'parent') gen -= 1;
      if (relationType == 'child') gen += 1;
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existingPerson != null
                      ? 'Edit ${existingPerson.fullName}'
                      : relative == null
                          ? 'Add Family Member'
                          : 'Add ${relationType?.toUpperCase()} of${relative.firstName}',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                Center(
                  child: GestureDetector(
                    onTap: uploadingPhoto
                        ? null
                        : () async {
                            setModalState(() => uploadingPhoto = true);
                            final url = await PhotoService.pickAndUploadPortrait(
                                _activeTree!.id);
                            setModalState(() {
                              if (url != null) photoUrl = url;
                              uploadingPhoto = false;
                            });
                          },
                    child: Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        CircleAvatar(
                          radius: 40,
                          backgroundColor:
                              const Color(0xFF007AFF).withValues(alpha: 0.12),
                          backgroundImage: photoUrl != null
                              ? NetworkImage(photoUrl!)
                              : null,
                          child: uploadingPhoto
                              ? const CupertinoActivityIndicator()
                              : photoUrl == null
                                  ? const Icon(CupertinoIcons.camera_fill,
                                      size: 28, color: Color(0xFF007AFF))
                                  : null,
                        ),
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: const BoxDecoration(
                            color: Color(0xFF007AFF),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(CupertinoIcons.pencil,
                              size: 13, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: firstCtrl,
                        decoration: const InputDecoration(
                          labelText: 'First Name',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: lastCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Last Name',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: maidenCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Maiden / Birth Surname (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: placeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Birthplace / Village / City (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bioCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Short Bio / Notes (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                CupertinoButton.filled(
                  onPressed: () async {
                    if (firstCtrl.text.trim().isEmpty) return;

                    if (existingPerson != null) {
                      await supabase.from('people').update({
                        'first_name': firstCtrl.text.trim(),
                        'last_name': lastCtrl.text.trim(),
                        'maiden_name': maidenCtrl.text.trim(),
                        'birth_place': placeCtrl.text.trim(),
                        'bio': bioCtrl.text.trim(),
                        'photo_url': photoUrl,
                      }).eq('id', existingPerson.id);
                    } else {
                      final newPerson = await supabase
                          .from('people')
                          .
