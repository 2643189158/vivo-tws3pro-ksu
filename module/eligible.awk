function flush(){if(ok && bond && ascs && length(addr)==17) print toupper(addr)}
/^\[/{flush();addr=$0;sub(/^\[/,"",addr);sub(/\]$/,"",addr);ok=bond=ascs=0}
/^Name = /{ok=(tolower($0)~/^name = (vivo|iqoo)[ _-]*(tws|wireless|buds|headphones?|earphones?|蓝牙耳机)/)}
/^LinkKey = |^LE_KEY_PENC = /{bond=1}
/^Service(Le)? = .*0000184e-/{ascs=1}
END{flush()}
