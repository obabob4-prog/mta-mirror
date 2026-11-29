-- Generated using GM2MC ( GTA:SA Models To MTA:SA Converter ) by SoRa

addEventHandler('onClientResourceStart',resourceRoot,function () 
txd = engineLoadTXD( 'ByOVER_PALHACO.txd' ) 
engineImportTXD( txd, 51 ) 
dff = engineLoadDFF('ByOVER_PALHACO.dff', 51) 
engineReplaceModel( dff, 51 )
end)
