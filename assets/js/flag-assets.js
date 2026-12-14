/* Katalog wspólnych flag — wszystkie moduły korzystają z tych samych plików. */
const FLAG_FILES={
 "Austria":"AUT.png","Bułgaria":"BUL.png","Czechy":"CZE.png","Estonia":"EST.png",
 "Finlandia":"FIN.png","Francja":"FRA.png","Japonia":"JPN.svg","Kanada":"CAN.png",
 "Kazachstan":"KAZ.svg","Korea Południowa":"KOR.png","Niemcy":"GER.svg","Norwegia":"NOR.png",
 "Polska":"POL.png","Rumunia":"ROM.png","Rosja":"RUS.png","Słowenia":"SLO.svg",
 "Szwajcaria":"SUI.png","Szwecja":"SWE.svg","Turcja":"TUR.png","Ukraina":"UKR.png",
 "USA":"USA.png","Włochy":"ITA.png"
};
export function flagUrl(country){
 const file=FLAG_FILES[String(country||"").trim()];
 return file?new URL(`../source/flags/${file.endsWith(".svg")?file:file}`,import.meta.url).href:"";
}
export function flagImage(country,className="nationality-flag"){
 const src=flagUrl(country);if(!src)return null;
 const img=document.createElement("img");img.className=className;img.src=src;img.alt=`Flaga: ${country}`;img.width=24;img.height=16;img.loading="lazy";return img;
}
