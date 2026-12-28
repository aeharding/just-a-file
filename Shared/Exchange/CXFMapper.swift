import AuthenticationServices
import Foundation

public struct VaultImportSummary: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let sourceDescription: String
    public let addedPasskeys: Int
    public let addedPasswords: Int
    public let updatedItems: Int
    public let skippedDuplicates: Int

    public init(
        id: UUID = UUID(),
        sourceDescription: String,
        addedPasskeys: Int,
        addedPasswords: Int,
        updatedItems: Int,
        skippedDuplicates: Int
    ) {
        self.id = id
        self.sourceDescription = sourceDescription
        self.addedPasskeys = addedPasskeys
        self.addedPasswords = addedPasswords
        self.updatedItems = updatedItems
        self.skippedDuplicates = skippedDuplicates
    }

    public var totalAdded: Int { addedPasskeys + addedPasswords }
}

public enum CXFMapper {
    public static func vaultItems(from exported: ASExportedCredentialData) -> [VaultItem] {
        var result: [VaultItem] = []

        for account in exported.accounts {
            for item in account.items {
                var passkeys: [VaultPasskey] = []
                var password: VaultPassword?
                var totp: VaultTOTP?
                var notes: [String] = []
                var extraCredentials: [Data] = []

                let created = item.created ?? exported.timestamp
                let modified = item.lastModified ?? created

                for credential in item.credentials {
                    switch credential {
                    case .passkey(let pk):
                        passkeys.append(
                            VaultPasskey(
                                credentialID: pk.credentialID,
                                relyingPartyIdentifier: pk.relyingPartyIdentifier,
                                userName: pk.userName,
                                userDisplayName: pk.userDisplayName,
                                userHandle: pk.userHandle,
                                privateKeyPKCS8: pk.key,
                                signCount: 0,
                                createdAt: created
                            )
                        )
                    case .basicAuthentication(let basic):
                        let user = basic.userName?.value ?? ""
                        let pass = basic.password?.value ?? ""
                        if !user.isEmpty || !pass.isEmpty {
                            password = VaultPassword(username: user, password: pass)
                        }
                    case .totp(let code):
                        totp = VaultTOTP(
                            secret: code.secret,
                            period: code.period,
                            digits: code.digits,
                            algorithm: code.algorithm.rawValue,
                            issuer: code.issuer,
                            userName: code.userName
                        )
                    case .note(let note):
                        if !note.content.value.isEmpty {
                            notes.append(note.content.value)
                        }
                    default:
                        if let encoded = try? JSONEncoder().encode(credential) {
                            extraCredentials.append(encoded)
                        }
                    }
                }

                let urls = item.scope?.urls.map(\.absoluteString) ?? []
                let combinedNotes = notes.isEmpty ? nil : notes.joined(separator: "\n\n")

                if passkeys.isEmpty {
                    guard password != nil || totp != nil || combinedNotes != nil || !extraCredentials.isEmpty else {
                        continue
                    }
                    result.append(
                        VaultItem(
                            rawCXFID: item.id,
                            title: item.title,
                            subtitle: item.subtitle,
                            favorite: item.favorite,
                            tags: item.tags,
                            createdAt: created,
                            modifiedAt: modified,
                            urls: urls,
                            passkey: nil,
                            password: password,
                            totp: totp,
                            notes: combinedNotes,
                            rawExtraCredentials: extraCredentials
                        )
                    )
                } else {
                    for (index, passkey) in passkeys.enumerated() {
                        let isFirst = index == 0
                        let itemTitle: String
                        if !item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            itemTitle = isFirst ? item.title : "\(item.title) (\(passkey.userName))"
                        } else {
                            itemTitle = passkey.relyingPartyIdentifier
                        }
                        result.append(
                            VaultItem(
                                rawCXFID: isFirst ? item.id : VaultDatabase.makeRandomID(),
                                title: itemTitle,
                                subtitle: item.subtitle ?? passkey.userName,
                                favorite: item.favorite,
                                tags: item.tags,
                                createdAt: created,
                                modifiedAt: modified,
                                urls: urls.isEmpty ? ["https://\(passkey.relyingPartyIdentifier)"] : urls,
                                passkey: passkey,
                                password: isFirst ? password : nil,
                                totp: isFirst ? totp : nil,
                                notes: isFirst ? combinedNotes : nil,
                                rawExtraCredentials: isFirst ? extraCredentials : []
                            )
                        )
                    }
                }
            }
        }

        return result
    }

    public static func exportedCredentialData(
        items: [VaultItem],
        database: VaultDatabase,
        formatVersion: ASExportedCredentialData.FormatVersion = .v1,
        timestamp: Date = Date()
    ) -> ASExportedCredentialData {
        let importableItems: [ASImportableItem] = items.map { item in
            var credentials: [ASImportableCredential] = []

            if let passkey = item.passkey {
                credentials.append(
                    .passkey(
                        ASImportableCredential.Passkey(
                            credentialID: passkey.credentialID,
                            relyingPartyIdentifier: passkey.relyingPartyIdentifier,
                            userName: passkey.userName,
                            userDisplayName: passkey.userDisplayName,
                            userHandle: passkey.userHandle,
                            key: passkey.privateKeyPKCS8
                        )
                    )
                )
            }

            if let password = item.password {
                credentials.append(
                    .basicAuthentication(
                        ASImportableCredential.BasicAuthentication(
                            userName: ASImportableEditableField(
                                id: nil,
                                fieldType: .string,
                                value: password.username,
                                label: "Username"
                            ),
                            password: ASImportableEditableField(
                                id: nil,
                                fieldType: .concealedString,
                                value: password.password,
                                label: "Password"
                            )
                        )
                    )
                )
            }

            if let totp = item.totp {
                let alg = ASImportableCredential.TOTP.Algorithm(rawValue: totp.algorithm) ?? .sha1
                credentials.append(
                    .totp(
                        ASImportableCredential.TOTP(
                            secret: totp.secret,
                            period: totp.period,
                            digits: totp.digits,
                            userName: totp.userName,
                            algorithm: alg,
                            issuer: totp.issuer
                        )
                    )
                )
            }

            if let notes = item.notes, !notes.isEmpty {
                credentials.append(
                    .note(
                        ASImportableCredential.Note(
                            content: ASImportableEditableField(
                                id: nil,
                                fieldType: .string,
                                value: notes,
                                label: "Notes"
                            )
                        )
                    )
                )
            }

            for rawExtra in item.rawExtraCredentials {
                if let decoded = try? JSONDecoder().decode(ASImportableCredential.self, from: rawExtra) {
                    credentials.append(decoded)
                }
            }

            let parsedURLs: [URL] = item.urls.compactMap { raw in
                if let url = URL(string: raw), url.scheme != nil {
                    return url
                }
                return URL(string: "https://\(raw)")
            }
            let scope: ASImportableCredentialScope?
            if !parsedURLs.isEmpty {
                scope = ASImportableCredentialScope(urls: parsedURLs)
            } else if let rp = item.passkey?.relyingPartyIdentifier,
                      let url = URL(string: "https://\(rp)") {
                scope = ASImportableCredentialScope(urls: [url])
            } else {
                scope = nil
            }

            return ASImportableItem(
                id: item.rawCXFID,
                created: item.createdAt,
                lastModified: item.modifiedAt,
                title: item.displayTitle,
                subtitle: item.subtitle ?? item.displayAccountLabel,
                favorite: item.favorite,
                scope: scope,
                credentials: credentials,
                tags: item.tags
            )
        }

        let account = ASImportableAccount(
            id: database.accountID,
            userName: database.accountUserName,
            email: database.accountEmail,
            fullName: database.accountFullName,
            collections: [],
            items: importableItems
        )

        return ASExportedCredentialData(
            accounts: [account],
            formatVersion: formatVersion,
            exporterRelyingPartyIdentifier: AppConfiguration.exporterRPID,
            exporterDisplayName: AppConfiguration.appDisplayName,
            timestamp: timestamp
        )
    }

    public static func merge(
        importedItems: [VaultItem],
        into database: inout VaultDatabase,
        sourceDescription: String
    ) -> VaultImportSummary {
        var addedPasskeys = 0
        var addedPasswords = 0
        var updatedItems = 0
        var skippedDuplicates = 0

        for incoming in importedItems {
            if let incomingPK = incoming.passkey,
               let existingIdx = database.items.firstIndex(where: { existing in
                   guard let pk = existing.passkey else { return false }
                   return pk.relyingPartyIdentifier.caseInsensitiveCompare(incomingPK.relyingPartyIdentifier) == .orderedSame
                       && pk.credentialID == incomingPK.credentialID
               }) {
                var existing = database.items[existingIdx]
                var didUpdate = false
                if existing.password == nil, let incomingPassword = incoming.password {
                    existing.password = incomingPassword
                    didUpdate = true
                }
                if existing.totp == nil, let incomingTOTP = incoming.totp {
                    existing.totp = incomingTOTP
                    didUpdate = true
                }
                if existing.notes == nil, let incomingNotes = incoming.notes {
                    existing.notes = incomingNotes
                    didUpdate = true
                }
                if didUpdate {
                    existing.modifiedAt = Date()
                    database.items[existingIdx] = existing
                    updatedItems += 1
                } else {
                    skippedDuplicates += 1
                }
                continue
            }

            if incoming.passkey == nil, let incomingPW = incoming.password,
               let existingIdx = database.items.firstIndex(where: { existing in
                   guard existing.passkey == nil, let pw = existing.password else { return false }
                   let existingKey = (existing.primaryDomain ?? existing.displayTitle).lowercased()
                   let incomingKey = (incoming.primaryDomain ?? incoming.displayTitle).lowercased()
                   return existingKey == incomingKey
                       && pw.username.lowercased() == incomingPW.username.lowercased()
               }) {
                if database.items[existingIdx].password?.password != incomingPW.password {
                    database.items[existingIdx].password = incomingPW
                    database.items[existingIdx].modifiedAt = Date()
                    updatedItems += 1
                } else {
                    skippedDuplicates += 1
                }
                continue
            }

            database.items.insert(incoming, at: 0)
            if incoming.passkey != nil {
                addedPasskeys += 1
            } else if incoming.password != nil {
                addedPasswords += 1
            }
        }

        return VaultImportSummary(
            sourceDescription: sourceDescription,
            addedPasskeys: addedPasskeys,
            addedPasswords: addedPasswords,
            updatedItems: updatedItems,
            skippedDuplicates: skippedDuplicates
        )
    }
}
