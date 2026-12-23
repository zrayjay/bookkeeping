import 'ledger_import_models.dart';

abstract class ImportFilePicker {
  Future<PickedImportFile?> pick();
}
