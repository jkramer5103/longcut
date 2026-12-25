package io.github.norobb.longcut.data

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import kotlinx.serialization.json.Json

private const val CIPHER = "AES/GCM/NoPadding"
private const val ALIAS = "ai"

/** Der Schlüssel dazu verlässt den Keystore nicht; er lässt sich nur benutzen. */
private fun keystoreKey(): SecretKey {
    val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
    (store.getKey(ALIAS, null) as SecretKey?)?.let { return it }
    val spec = KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
        .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
        .setKeySize(256)
        .build()
    return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply { init(spec) }.generateKey()
}

/**
 * Das Konto beim KI-Anbieter, verschlüsselt. Schlüssel und Adresse liegen in einem Stück,
 * damit nie ein Schlüssel an eine Adresse geht, für die er nicht eingegeben wurde.
 */
class KeyVault(private val file: File, private val key: () -> SecretKey = ::keystoreKey) {
    fun save(account: AiAccount) {
        val cipher = Cipher.getInstance(CIPHER).apply { init(Cipher.ENCRYPT_MODE, key()) }
        val sealed = cipher.doFinal(Json.encodeToString(AiAccount.serializer(), account).encodeToByteArray())
        val tmp = File(file.path + ".tmp")
        tmp.writeBytes(byteArrayOf(cipher.iv.size.toByte()) + cipher.iv + sealed)
        check(tmp.renameTo(file)) { "rename" }
    }

    /** null, wenn nichts gespeichert ist oder es sich nicht mehr öffnen lässt. */
    fun load(): AiAccount? = runCatching {
        val bytes = file.readBytes()
        val n = bytes[0].toInt()
        val cipher = Cipher.getInstance(CIPHER)
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes, 1, n))
        Json.decodeFromString(AiAccount.serializer(), cipher.doFinal(bytes, 1 + n, bytes.size - 1 - n).decodeToString())
    }.getOrNull()

    fun delete() {
        file.delete()
    }
}
