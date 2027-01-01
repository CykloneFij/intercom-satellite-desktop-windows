#pragma once

#include <QSslConfiguration>
#include <QString>

class Config;

/**
 * Encryption as Kiosk Satellite and the Android app use it: self-signed certificates, taken
 * without a check, as kiosks take each other's. TLS keeps calls from being overheard; the intercom
 * key's token decides who may call.
 */
namespace Tls {

/** This app's certificate and key, made on first use and kept in the settings. */
bool server(Config &config, QSslConfiguration *out, QString *error);

/** For connecting to a peer: any certificate is taken. */
QSslConfiguration client();

}  // namespace Tls
