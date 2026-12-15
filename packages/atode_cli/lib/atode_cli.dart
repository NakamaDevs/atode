/// The Atode command-line client as a library.
///
/// The Alfred workflow (#28), the MCP server (#29), and the desktop app
/// (#30) reuse it:
///
/// - [AtodeService] saves, lists, searches, changes, and syncs the links of
///   one profile. [openProfileService] opens it on this computer.
/// - [TokenVault] keeps the token: [MacKeychainVault], [SecretToolVault],
///   and [EnvironmentVault]. An app can give its own.
/// - [SignIn] is the seam for sign-in. [BrowserSignIn] opens the sign-in
///   page of the server (#53), and [PastedTokenSignIn] takes a token.
/// - [openProfileArea], [Profile], and [ProfileLock] keep the local copy:
///   each link in a bucket file, and each other key in a plain file.
/// - [LocalLinkPort] and [serveMcp] are the local MCP server (#29).
/// - [runAtode] runs one command line, as the `atode` binary does.
library;

export 'src/atode_api.dart';
export 'src/atode_service.dart';
export 'src/cli/cli_io.dart';
export 'src/cli/runner.dart'
    show ExitCodes, defaultServerUrl, deviceLabel, jsonSchema, runAtode;
export 'src/import/goodlinks/goodlinks_cli.dart';
export 'src/import/goodlinks/goodlinks_import.dart';
export 'src/import/goodlinks/goodlinks_mapper.dart';
export 'src/import/goodlinks/goodlinks_pager.dart';
export 'src/import/goodlinks/import_checkpoint.dart';
export 'src/import/goodlinks/import_sender.dart';
export 'src/import/goodlinks/import_sink.dart';
export 'src/mcp/local_port.dart';
export 'src/mcp/serve.dart';
export 'src/sign_in/browser_sign_in.dart';
export 'src/sign_in/sign_in.dart';
export 'src/store/file_storage_area.dart';
export 'src/store/profile.dart';
export 'src/store/profile_area.dart';
export 'src/sync/link_sync.dart';
export 'src/sync/storage_area.dart';
export 'src/sync/sync_state.dart';
export 'src/system.dart';
export 'src/vault/mac_keychain_vault.dart';
export 'src/vault/secret_tool_vault.dart';
export 'src/vault/token_vault.dart';
export 'src/version.dart';
