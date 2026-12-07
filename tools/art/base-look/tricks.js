const TRICKS=[
['Bottom turn','Bottom turn','Drawn bottom turn','Deep power bottom turn','1 to 3','Link move, not scored alone'],
['Top turn','Re-entry','Snap','Layback hack','2 to 4','4 to 6 for one big turn'],
['Cutback','Cutback','Roundhouse','Foam rebound','2 to 4','5 to 7 when it lands in the pocket'],
['Carve','Rail carve','Power carve','Down carve','2 to 4','5 to 7 on a big open face'],
['Floater','Foam climb','Floater','Long floater','2 to 3','2 to 5, filler unless over a big section'],
['Air','Straight air','Grab air','Air reverse','3 to 5','6 to 8, air reverses average about 7'],
['Air rotation (new)','Alley-oop','Air reverse 360','Full rotation or rodeo','5','7 to 9.5 when landed clean'],
['Tail release (new)','Tail slide','Blowtail','Fins-free snap','3 to 4','5 to 7'],
['Tube','Crouch or pig-dog','Rail grab','Deep tube with spit exit','3 to 5','8 to 10 for a deep, long one'],
['Style holds (new)','Hand drag','Soul arch','Claim on exit','1 to 2','Adds style points, not a score by itself'],
['Gun only (new)','Late drop','Big wave bottom turn','Bail and hold-down','4 to 5','8 to 10 at Jaws or Mavericks'],
['Longboard only (new)','Cross-step','Hang five','Hang ten','2 to 4','Judged on a separate longboard scale'],
];
window.addEventListener('load',()=>{document.getElementById('tricks').innerHTML=TRICKS.map(r=>'<tr>'+r.map(c=>'<td>'+c+'</td>').join('')+'</tr>').join('')});
