import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/common.dart';
import '../data/profile_repository.dart';

const pakistanProvinces = ['Punjab', 'Sindh', 'Khyber Pakhtunkhwa', 'Balochistan', 'Islamabad Capital Territory', 'Gilgit-Baltistan', 'Azad Jammu and Kashmir'];

Future<Address?> showAddressForm(BuildContext context, {Address? existing}) => showModalBottomSheet<Address>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => AddressForm(existing: existing),
);

class AddressForm extends ConsumerStatefulWidget {
  const AddressForm({super.key, this.existing});
  final Address? existing;

  @override
  ConsumerState<AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends ConsumerState<AddressForm> {
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(text: widget.existing?.label ?? 'Home');
  late final _name = TextEditingController(text: widget.existing?.recipient);
  late final _phone = TextEditingController(text: widget.existing?.phone);
  late final _l1 = TextEditingController(text: widget.existing?.line1);
  late final _l2 = TextEditingController(text: widget.existing?.line2);
  late final _city = TextEditingController(text: widget.existing?.city);
  late final _postal = TextEditingController(text: widget.existing?.postalCode);
  late String _province = widget.existing?.province ?? 'Sindh';
  late bool _default = widget.existing?.isDefault ?? true;
  bool _busy = false;

  String? _req(String? v) => (v == null || v.trim().length < 2) ? 'Required' : null;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final a = await ref.read(profileRepositoryProvider).saveAddress({
        if (widget.existing != null) 'id': widget.existing!.id,
        'label': _label.text.trim(),
        'recipient': _name.text.trim(),
        'phone': _phone.text.trim(),
        'line1': _l1.text.trim(),
        'line2': _l2.text.trim().isEmpty ? null : _l2.text.trim(),
        'city': _city.text.trim(),
        'province': _province,
        'postal_code': _postal.text.trim().isEmpty ? null : _postal.text.trim(),
        'is_default': _default,
      });
      ref.invalidate(addressesProvider);
      if (mounted) Navigator.pop(context, a);
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
    child: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.existing == null ? 'New delivery address' : 'Edit address', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _label,
                    decoration: InputDecoration(labelText: bvT('Label (Home, Office)')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _name,
                    decoration: InputDecoration(labelText: bvT('Recipient name')),
                    validator: _req,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: bvT('Mobile number'), hintText: bvT('03XX XXXXXXX')),
              validator: (v) => RegExp(r'^\+?[0-9 \-]{10,15}$').hasMatch(v?.trim() ?? '') ? null : 'Enter a valid mobile number',
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _l1,
              decoration: InputDecoration(labelText: bvT('House / street / area')),
              validator: _req,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _l2,
              decoration: InputDecoration(labelText: bvT('Landmark (optional)')),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _city,
                    decoration: InputDecoration(labelText: bvT('City')),
                    validator: _req,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _postal,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: bvT('Postal code')),
                    validator: (v) => (v == null || v.isEmpty || RegExp(r'^\d{5}$').hasMatch(v)) ? null : '5 digits',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _province,
              decoration: InputDecoration(labelText: bvT('Province')),
              items: [for (final p in pakistanProvinces) DropdownMenuItem(value: p, child: Text(p))],
              onChanged: (v) => setState(() => _province = v!),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: SpaceText(bvT('Set as default address')),
              value: _default,
              onChanged: (v) => setState(() => _default = v),
            ),
            FilledButton(onPressed: _busy ? null : _save, child: Text(bvT('Save address'))),
          ],
        ),
      ),
    ),
  );
}
