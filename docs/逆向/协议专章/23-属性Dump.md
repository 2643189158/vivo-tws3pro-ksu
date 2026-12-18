# x200u bluetooth/audio prop keys

## system

### /system/build.prop  (sha1 d8cec436c368ae8b8397105511960b880ea933e9)

- media.stagefright.enable-fma2dp=true
- media.stagefright.thumbnail.prefer_hw_codecs=true
- ro.bluetooth.library_name=libbluetooth_qti.so
- tunnel.audio.encode=true
- debug.stagefright.ccodec=1
- persist.vivo.apmd.dualdata.allowtxsharing=true
- persist.vivo.audio.record.volumeproc.enable=true
- persist.vendor.qcom.bluetooth.qhs_enable=true
- persist.vendor.qcom.bluetooth.qhs_support=255
- persist.vendor.qcom.bluetooth.enable.swb=false
- persist.vendor.qcom.bluetooth.enable.swbpm=false
- persist.vivo.bluetooth.turnon_package=unknow
- persist.vivo.bluetooth.turnon_by=unknow
- persist.bluetooth.hwerr.occur=unknow
- persist.bluetooth.hwerr.code=unknow
- persist.bluetooth.name=unknow
- persist.bluetooth.need.recover=false
- persist.bluetooth.hwerr.state=unknow
- ro.vivo.lra.audioToHaptic.support=true
- ro.vivo.dsda.game_dualdata_support=true
- ro.vivo.dsda.dualdata_support=true
- ro.config.casually_sound=/system/media/audio/ui/casually_remove.ogg

### /system/etc/bbklog-config.prop  (sha1 f4dd9b54d7339bbfb0f8e06ed8d0543b4e662378)

- log.audio.checked = false
- log.audio.in.dump.checked = false
- log.audio.out.dump.checked = false
- log.tws.checked = false

## system_ext

### /etc/build.prop  (sha1 dc46e9727cfeeed2db930eba8ced7f7bb92c70c8)

- ro.audio.ihaladaptervendorextension_enabled=true
- bluetooth.profile.a2dp.source.enabled=true
- bluetooth.profile.avrcp.target.enabled=true
- bluetooth.profile.avrcp.controller.enabled=false
- bluetooth.profile.hfp.ag.enabled=true
- bluetooth.profile.gatt.enabled=true
- bluetooth.profile.hid.host.enabled=true
- bluetooth.profile.hid.device.enabled=true
- bluetooth.profile.map.server.enabled=true
- bluetooth.profile.opp.enabled=true
- bluetooth.profile.pbap.server.enabled=true
- bluetooth.profile.bas.client.enabled=true
- bluetooth.device_id.vendor_id=0x001D
- bluetooth.profile.sap.server.enabled=false
- bluetooth.profile.pbap.sim.enabled=false
- bluetooth.profile.pan.nap.enabled=true
- bluetooth.profile.pan.panu.enabled=true
- bluetooth.hfp.codec_aptx_voice.enabled=false
- bluetooth.hfp.swb.aptx.power_management.enabled=true
- ro.bluetooth.leaudio_offload.supported=true
- bluetooth.device.class_of_device=90,2,12
- persist.bluetooth.leaudio_offload.disabled=false
- persist.bluetooth.leaudio.bypass_allow_list=true
- bluetooth.leaudio.dual_bidirection_swb.supported=true
- persist.bluetooth.leaudio.notify.idle.during.call=false
- persist.vendor.bluetooth.haltest=true
- bluetooth.core.le.max_number_of_concurrent_connections=10
- bluetooth.ble.iso_min_connection_interval=24
- bluetooth.ble.iso_max_connection_interval=40

## product

### /etc/build.prop  (sha1 940952bba6b1ef1926ce5dc9ab8bdd48302785fa)

- ro.product.ab_ota_partitions=abl,aop,aop_config,bluetooth,boot,cpucp,cpucp_dtb,devcfg,dsp,dtbo,featenabler,hyp,imagefv,init_boot,keymaster,modem,multiimgoem,multiimgqti,odm,oem,pdp,pdp_cdb,product,pvmfw,qupfw,recovery,shrm,soccp_dcd,soccp_debug,spuservice,storage,system,system_dlkm,system_ext,tz,uefi,uefisecapp,vbmeta,vbmeta_oem,vbmeta_system,vbmeta_vgc,vendor,vendor_boot,vendor_dlkm,vgc,vm-bootsys,xbl,xbl_config,xbl_ramdump
- audio.offload.video=true
- audio.deep_buffer.media=true
- audio.sys.noisy.broadcast.delay=500
- audio.sys.mute.latency.factor=2
- audio.sys.routing.latency=0
- audio.offload.min.duration.secs=30
- audio.sys.offload.pstimeout.secs=3
- media.stagefright.audio.deep=false
- aaudio.mmap_policy=2
- aaudio.mmap_exclusive_policy=2
- aaudio.hw_burst_min_usec=2000
- audio.timecheck.timeout_duration_ms=8000

## odm

### /etc/build.prop  (sha1 55d798f487d67dfec38ebdbf27436b5434705ace)

- vendor.audio.feature.deepbuffer_as_primary.enable=false
- vendor.audio.feature.dynamic_ecns.enable=true

## system_dlkm

### /etc/build.prop  (sha1 2755f8f9fcec6b8ed7941f83e0deb2fed0aca87f)


## vendor_dlkm

### /etc/build.prop  (sha1 74d5acfc005ec594b92ae6f48c391e8fb871d5bb)


# iqoo13 bluetooth/audio prop keys

## system_ext

### /etc/build.prop  (sha1 34693310cb211f7d0adf16f593c57d544e6495f9)

- ro.audio.ihaladaptervendorextension_enabled=true
- bluetooth.profile.a2dp.source.enabled=true
- bluetooth.profile.avrcp.target.enabled=true
- bluetooth.profile.avrcp.controller.enabled=false
- bluetooth.profile.hfp.ag.enabled=true
- bluetooth.profile.gatt.enabled=true
- bluetooth.profile.hid.host.enabled=true
- bluetooth.profile.hid.device.enabled=true
- bluetooth.profile.map.server.enabled=true
- bluetooth.profile.opp.enabled=true
- bluetooth.profile.pbap.server.enabled=true
- bluetooth.profile.bas.client.enabled=true
- bluetooth.device_id.vendor_id=0x001D
- bluetooth.profile.sap.server.enabled=false
- bluetooth.profile.pbap.sim.enabled=false
- bluetooth.profile.pan.nap.enabled=true
- bluetooth.profile.pan.panu.enabled=true
- bluetooth.hfp.codec_aptx_voice.enabled=false
- bluetooth.hfp.swb.aptx.power_management.enabled=true
- ro.bluetooth.leaudio_offload.supported=true
- bluetooth.device.class_of_device=90,2,12
- persist.bluetooth.leaudio_offload.disabled=false
- persist.bluetooth.leaudio.bypass_allow_list=true
- bluetooth.leaudio.dual_bidirection_swb.supported=true
- persist.bluetooth.leaudio.notify.idle.during.call=false
- persist.vendor.bluetooth.haltest=true
- bluetooth.core.le.max_number_of_concurrent_connections=10
- bluetooth.ble.iso_min_connection_interval=24
- bluetooth.ble.iso_max_connection_interval=40

## product

### /etc/build.prop  (sha1 2352d4da3193ec35aff2149d21c0ff994e668968)

- ro.product.ab_ota_partitions=abl,aop,aop_config,bluetooth,boot,cpucp,cpucp_dtb,devcfg,dsp,dtbo,featenabler,hyp,imagefv,init_boot,keymaster,modem,multiimgoem,multiimgqti,odm,oem,pdp,pdp_cdb,product,pvmfw,qupfw,recovery,shrm,soccp_dcd,soccp_debug,spuservice,storage,system,system_dlkm,system_ext,tz,uefi,uefisecapp,vbmeta,vbmeta_oem,vbmeta_system,vbmeta_vgc,vendor,vendor_boot,vendor_dlkm,vgc,vm-bootsys,xbl,xbl_config,xbl_ramdump
- audio.offload.video=true
- audio.deep_buffer.media=true
- audio.sys.noisy.broadcast.delay=500
- audio.sys.mute.latency.factor=2
- audio.sys.routing.latency=0
- audio.offload.min.duration.secs=30
- audio.sys.offload.pstimeout.secs=3
- media.stagefright.audio.deep=false
- aaudio.mmap_policy=2
- aaudio.mmap_exclusive_policy=2
- aaudio.hw_burst_min_usec=2000
- audio.timecheck.timeout_duration_ms=8000

## odm

### /etc/build.prop  (sha1 26f6497b6daa9a2f109213b15f6683bca0295adc)

- vendor.audio.feature.deepbuffer_as_primary.enable=false
- vendor.audio.feature.dynamic_ecns.enable=true

## system_dlkm

### /etc/build.prop  (sha1 ff34bfc8e76a296657e313632c4de6af58fbafd7)


## vendor_dlkm

### /etc/build.prop  (sha1 daa7f39d99cc55e2a6b7db5fa6673e5dec6767f4)


