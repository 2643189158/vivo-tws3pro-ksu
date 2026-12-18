function flush(){if(ok && bond && (ascs || (pro && br && le)) && length(addr)==17) print toupper(addr)}
/^\[/{flush();addr=$0;sub(/^\[/,"",addr);sub(/\]$/,"",addr);ok=bond=ascs=pro=br=le=0}
/^Name = /{ok=(tolower($0)~/^name = (vivo|iqoo)[ _-]*(tws|wireless|buds|headphones?|earphones?|蓝牙耳机)/)}
/^Name = /{pro=(tolower($0)=="name = vivo tws 3 pro")}
/^LinkKey = /{bond=br=1}
/^LE_KEY_PENC = /{bond=le=1}
/^Service(Le)? = .*0000184e-/{ascs=1}
END{flush()}
