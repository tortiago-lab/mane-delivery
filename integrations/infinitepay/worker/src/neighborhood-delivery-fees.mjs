// Keep in sync with lib/services/neighborhood_delivery_fees.dart.
// These are server-owned rates; never accept a rate supplied by the buyer.
const defaults = Object.freeze({
  'Saco Grande':5, 'Monte Verde':7, 'João Paulo':8,
  'Cacupé':9, 'Itacorubi':10, 'Santa Mônica':12,
});
const normalize = value => String(value).trim().toLowerCase().normalize('NFD')
  .replace(/[\u0300-\u036f]/g,'').replace(/[^a-z0-9]+/g,'-');
export function restaurantDeliveryFees(settings) {
  const fees = {...defaults};
  const raw = settings?.deliveryFees;
  if (raw && typeof raw === 'object' && !Array.isArray(raw)) {
    for (const [name,value] of Object.entries(raw)) {
      const key=name.trim();
      const text=typeof value==='string'?value.trim().replace(',','.'):null;
      const fee=typeof value==='number'?value:text?Number(text):NaN;
      if (!key || !Number.isFinite(fee) || fee<0) continue;
      for(const existing of Object.keys(fees)) if(normalize(existing)===normalize(key)) delete fees[existing];
      fees[key]=fee;
    }
  }
  return fees;
}
