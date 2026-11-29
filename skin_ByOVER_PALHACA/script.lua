-- Generated using GM2MC ( GTA:SA Models To MTA:SA Converter ) by SoRa

addEventHandler('onClientResourceStart',resourceRoot,function () 
txd = engineLoadTXD( 'ByOVER_PALHACA.txd' ) 
engineImportTXD( txd, 40 ) 
dff = engineLoadDFF('ByOVER_PALHACA.dff', 40) 
engineReplaceModel( dff, 40 )
end)
