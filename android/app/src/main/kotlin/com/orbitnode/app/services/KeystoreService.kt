package com.orbitnode.app.services

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import java.util.concurrent.ConcurrentHashMap
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class KeystoreException(message: String, cause: Throwable? = null) : Exception(message, cause)

interface SecretStoring {
    @Throws(KeystoreException::class)
    fun saveSecret(value: String, account: String)
    fun readSecret(account: String): String?
    fun deleteSecret(account: String)
}

object SecretAccount {
    const val DIGITAL_OCEAN_TOKEN = "digitalocean_api_token"
    const val GCP_SERVICE_ACCOUNT_JSON = "gcp_service_account_json"
    const val VULTR_API_KEY = "vultr_api_key"
    const val AWS_CREDENTIALS_JSON = "aws_credentials_json"
    const val ALIYUN_CREDENTIALS_JSON = "aliyun_credentials_json"
    const val AZURE_GLOBAL_CREDENTIALS_JSON = "azure_global_credentials_json"
    const val AZURE_CHINA_CREDENTIALS_JSON = "azure_china_credentials_json"
}

/**
 * Hardware-backed Android Keystore AES-256-GCM secret vault.
 * Zero external crypto libraries; keys never leave the Android Keystore.
 */
class AndroidKeystoreService(
    context: Context,
    private val keyAlias: String = "com.orbitnode.app.cloud_credentials_aes_key",
    prefsName: String = "orbitnode_keystore_secrets"
) : SecretStoring {
    private val prefs = context.getSharedPreferences(prefsName, Context.MODE_PRIVATE)

    @Synchronized
    override fun saveSecret(value: String, account: String) {
        try {
            val secretKey = getOrCreateSecretKey()
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, secretKey)
            val iv = cipher.iv
            val ciphertext = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
            val combined = ByteArray(1 + iv.size + ciphertext.size)
            combined[0] = iv.size.toByte()
            System.arraycopy(iv, 0, combined, 1, iv.size)
            System.arraycopy(ciphertext, 0, combined, 1 + iv.size, ciphertext.size)
            val encoded = Base64.encodeToString(combined, Base64.NO_WRAP)
            prefs.edit().putString(account, encoded).apply()
        } catch (e: Exception) {
            throw KeystoreException(L10n.tr("keychain.err.osstatus", e.message ?: "encrypt"), e)
        }
    }

    @Synchronized
    override fun readSecret(account: String): String? {
        val encoded = prefs.getString(account, null) ?: return null
        return try {
            val combined = Base64.decode(encoded, Base64.NO_WRAP)
            if (combined.size < 2) return null
            val ivLen = combined[0].toInt() and 0xFF
            if (combined.size <= 1 + ivLen) return null
            val iv = combined.copyOfRange(1, 1 + ivLen)
            val ciphertext = combined.copyOfRange(1 + ivLen, combined.size)
            val secretKey = getOrCreateSecretKey()
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, secretKey, GCMParameterSpec(128, iv))
            String(cipher.doFinal(ciphertext), Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }

    @Synchronized
    override fun deleteSecret(account: String) {
        prefs.edit().remove(account).apply()
    }

    private fun getOrCreateSecretKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = keyStore.getEntry(keyAlias, null) as? KeyStore.SecretKeyEntry
        if (existing != null) return existing.secretKey

        val keyGenerator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        val spec = KeyGenParameterSpec.Builder(
            keyAlias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        keyGenerator.init(spec)
        return keyGenerator.generateKey()
    }
}

class InMemorySecretStore : SecretStoring {
    private val map = ConcurrentHashMap<String, String>()
    override fun saveSecret(value: String, account: String) {
        map[account] = value
    }

    override fun readSecret(account: String): String? = map[account]
    override fun deleteSecret(account: String) {
        map.remove(account)
    }
}
