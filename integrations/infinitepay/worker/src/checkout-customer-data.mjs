// Server-loaded customer data only. Never log this object or put it in a URL.
const text = (value, max=200) => typeof value==='string' ? value.trim().slice(0,max) : '';
function phone(value) {
 const raw=text(value,40);
 const digits=raw.replace(/\D/g,'');
 if(raw.startsWith('+') && /^[1-9]\d{7,14}$/.test(digits)) return '+'+digits;
 if(/^55\d{10,11}$/.test(digits)) return '+'+digits;
 if(/^\d{10,11}$/.test(digits)) return '+55'+digits;
 return '';
}
export function checkoutCustomerData(profile={}, authEmail='') {
 const customer={};
 const name=text(profile.name);
 const email=text(authEmail)||text(profile.email);
 const phoneNumber=phone(profile.phone);
 if(name) customer.name=name;
 if(/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) customer.email=email;
 if(phoneNumber) customer.phone_number=phoneNumber;
 const source=profile.address??{};
 const address={};
 for(const key of ['street','number','neighborhood','city','complement']) {
   const value=key==='number'&&typeof source[key]==='number' ? String(source[key]) : text(source[key]);
   if(value) address[key]=value;
 }
 const cep=text(source.cep||source.zipCode||source.postalCode,20).replace(/\D/g,'');
 if(/^\d{8}$/.test(cep)) address.cep=cep;
 const state=text(source.state,40).toUpperCase();
 if(/^[A-Z]{2}$/.test(state)) address.state=state;
 return {...(Object.keys(customer).length?{customer}:{}),...(Object.keys(address).length?{address}:{})};
}
