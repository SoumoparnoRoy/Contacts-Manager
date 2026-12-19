import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/contact_rules.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/presentation/common/contact_provider.dart';
import 'package:contacts_manager/presentation/common/failure_message.dart';
import 'package:contacts_manager/presentation/contact_detail/contact_detail_screen.dart';
import 'package:contacts_manager/presentation/contact_form/contact_form.dart';
import 'package:contacts_manager/presentation/contacts_list/contact_card.dart';
import 'package:contacts_manager/presentation/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// One screen for both jobs: [contactId] null creates, else it edits.
class ContactFormScreen extends ConsumerWidget {
  const ContactFormScreen({super.key, this.contactId});

  final int? contactId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = contactId;
    if (id == null) return const _ContactForm(contact: null);
    return switch (ref.watch(contactProvider(id))) {
      AsyncData(value: final contact?) => _ContactForm(
        key: ValueKey(id),
        contact: contact,
      ),
      AsyncData() => _editScaffold(const ContactGoneMessage()),
      AsyncError(:final error) => _editScaffold(
        CenteredMessage(
          failureMessage(error is Failure ? error : UnknownFailure(error)),
        ),
      ),
      _ => _editScaffold(const Center(child: CircularProgressIndicator())),
    };
  }
}

Widget _editScaffold(Widget body) => Scaffold(
  appBar: AppBar(title: const Text('Edit contact')),
  body: body,
);

String? fieldMessage(DraftField field, DraftProblem? problem) =>
    switch ((field, problem)) {
      (_, null) => null,
      (DraftField.firstName, _) => 'Enter a first name',
      (DraftField.email || DraftField.phone, DraftProblem.missing) =>
        'Add a phone number or an email',
      (DraftField.email, DraftProblem.invalid) =>
        'Enter an email like name@example.com',
      (DraftField.phone, DraftProblem.invalid) => 'Enter 7 to 15 digits',
    };

class _ContactForm extends ConsumerStatefulWidget {
  const _ContactForm({super.key, required this.contact});

  /// The contact as the database has it now; null when creating.
  final Contact? contact;

  @override
  ConsumerState<_ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends ConsumerState<_ContactForm> {
  static const _maxContentWidth = 600.0;

  late ContactDraft _initial;
  late final _firstName = TextEditingController(text: _initial.firstName);
  late final _lastName = TextEditingController(text: _initial.lastName);
  late final _email = TextEditingController(text: _initial.email);
  late final _phone = TextEditingController(text: _initial.phone);
  final _focus = {for (final field in DraftField.values) field: FocusNode()};

  /// Set once the save succeeds, so leaving doesn't ask about discarding.
  bool _saved = false;

  int? get _contactId => widget.contact?.id;

  ContactDraft get _draft => ContactDraft(
    firstName: _firstName.text,
    lastName: _lastName.text,
    email: _email.text,
    phone: _phone.text,
  );

  bool get _dirty => _draft != _initial;

  @override
  void initState() {
    super.initState();
    final c = widget.contact;
    _initial = ContactDraft(
      firstName: c?.firstName ?? '',
      lastName: c?.lastName ?? '',
      email: c?.email ?? '',
      phone: c?.phone ?? '',
    );
    // Rebuild on every edit: the errors follow the text once shown, and the
    // back button needs to know whether there is anything to lose.
    for (final c in [_firstName, _lastName, _email, _phone]) {
      c.addListener(_changed);
    }
  }

  void _changed() => setState(() {});

  @override
  void didUpdateWidget(_ContactForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    final c = widget.contact;
    if (c == null) return;
    final stored = ContactDraft(
      firstName: c.firstName,
      lastName: c.lastName,
      email: c.email,
      phone: c.phone,
    );
    // A refresh can rewrite the stored contact while the form is open. Fields
    // the user hasn't touched follow it, so Save can't put the old value back.
    if (stored == _initial) return;
    void follow(TextEditingController field, String was, String now) {
      if (field.text == was) field.text = now;
    }

    follow(_firstName, _initial.firstName, stored.firstName);
    follow(_lastName, _initial.lastName, stored.lastName);
    follow(_email, _initial.email, stored.email);
    follow(_phone, _initial.phone, stored.phone);
    _initial = stored;
  }

  @override
  void dispose() {
    for (final c in [_firstName, _lastName, _email, _phone]) {
      c.dispose();
    }
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final draft = _draft;
    // An edit that changes nothing would still mark the contact Pending and
    // queue an update, so it just closes.
    if (_contactId != null &&
        ContactRules.normalize(draft) == ContactRules.normalize(_initial)) {
      _saved = true;
      Navigator.of(context).pop();
      return;
    }
    final id = await ref
        .read(contactFormProvider(_contactId).notifier)
        .save(draft);
    if (!mounted) return;
    if (id == null) {
      final problems = ContactRules.check(draft);
      final first = DraftField.values.where(problems.containsKey).firstOrNull;
      if (first != null) _focus[first]!.requestFocus();
      return;
    }
    _saved = true;
    if (_contactId == null) {
      // A new contact opens on its own page, so the user sees what was saved
      // and that it is waiting to sync.
      context.replace(AppRoutes.detail(id));
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text("Your changes to this contact won't be saved."),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final form = ref.watch(contactFormProvider(_contactId));
    ref.listen(contactFormProvider(_contactId), (previous, next) {
      final failure = next.failure;
      if (failure == null || failure == previous?.failure) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failureMessage(failure))));
    });

    final saving = form.saving;
    final problems = form.showErrors
        ? ContactRules.check(_draft)
        : const <DraftField, DraftProblem>{};
    String? error(DraftField field) => fieldMessage(field, problems[field]);

    return PopScope(
      canPop: _saved || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !saving) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Close',
            onPressed: () => Navigator.maybePop(context),
          ),
          title: Text(_contactId == null ? 'Create contact' : 'Edit contact'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: FilledButton(
                onPressed: saving ? null : _save,
                child: saving
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 8),
                          Text('Saving'),
                        ],
                      )
                    : const Text('Save'),
              ),
            ),
          ],
          bottom: saving
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(4),
                  child: LinearProgressIndicator(),
                )
              : null,
        ),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Center(child: _FormAvatar(contact: widget.contact)),
                const SizedBox(height: 24),
                _Field(
                  controller: _firstName,
                  focusNode: _focus[DraftField.firstName],
                  icon: Icons.person_outline,
                  label: 'First name',
                  helper: 'Required',
                  error: error(DraftField.firstName),
                  enabled: !saving,
                  keyboardType: TextInputType.name,
                  capitalization: TextCapitalization.words,
                  autofill: AutofillHints.givenName,
                ),
                _Field(
                  controller: _lastName,
                  label: 'Last name',
                  helper: 'Optional',
                  enabled: !saving,
                  keyboardType: TextInputType.name,
                  capitalization: TextCapitalization.words,
                  autofill: AutofillHints.familyName,
                ),
                _Field(
                  controller: _email,
                  focusNode: _focus[DraftField.email],
                  icon: Icons.mail_outline,
                  label: 'Email',
                  helper: 'Phone or email required',
                  error: error(DraftField.email),
                  enabled: !saving,
                  keyboardType: TextInputType.emailAddress,
                  autofill: AutofillHints.email,
                ),
                _Field(
                  controller: _phone,
                  focusNode: _focus[DraftField.phone],
                  icon: Icons.phone_outlined,
                  label: 'Phone',
                  helper: 'Phone or email required',
                  error: error(DraftField.phone),
                  enabled: !saving,
                  keyboardType: TextInputType.phone,
                  autofill: AutofillHints.telephoneNumber,
                  onSubmitted: (_) => _save(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FormAvatar extends StatelessWidget {
  const _FormAvatar({required this.contact});

  final Contact? contact;

  @override
  Widget build(BuildContext context) {
    final c = contact;
    if (c != null) return ContactAvatar(contact: c, radius: 48);
    final scheme = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: 48,
      backgroundColor: scheme.surfaceContainerHighest,
      child: Icon(
        Icons.person_outline,
        size: 48,
        color: scheme.onSurfaceVariant,
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.helper,
    required this.enabled,
    required this.keyboardType,
    required this.autofill,
    this.focusNode,
    this.icon,
    this.error,
    this.capitalization = TextCapitalization.none,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final IconData? icon;
  final String label;
  final String helper;
  final String? error;
  final bool enabled;
  final TextInputType keyboardType;
  final TextCapitalization capitalization;
  final String autofill;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      keyboardType: keyboardType,
      textCapitalization: capitalization,
      autocorrect: false,
      autofillHints: [autofill],
      textInputAction: onSubmitted == null
          ? TextInputAction.next
          : TextInputAction.done,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        // The last-name field has no icon of its own but lines up with the
        // others.
        icon: icon == null ? const SizedBox(width: 24) : Icon(icon),
        labelText: label,
        helperText: helper,
        errorText: error,
        errorMaxLines: 2,
        border: const OutlineInputBorder(),
      ),
    ),
  );
}
