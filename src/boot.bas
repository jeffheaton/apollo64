0 IF A<>0 THEN 610
1 POKE53280,0:POKE53281,0
500 PRINT"{clr}{red}{down}{down}{down}{down}{down}{down}{down}{down}{down}{down} {$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{$b9}{lightgray} ";
501 PRINT"  {orange}{$a2}{$a2}{$a2}{white}{$a2}{$bb}{orange}{$a2}{white}{$ac}{$a2}{$bb}{orange}{$a2}{$a2}{white}{$a2}{$bb}{orange}{$a2}{white}{$ac}{orange}{$a2}{$a2}{$a2}{white}{$ac}{orange}{$a2}{$a2}{$a2}{$a2}{white}{$a2}{$bb}{orange}";
502 PRINT"{$a2}{$a2}{$a2}{$a2}{white}{$a2}{$bb}{orange}{$a2}{$a2}{white}{$ac}{$bb}{orange}{$a2}{$a2}{lightgray}   {yellow}{rvs}{$b8}{$b8}{white}{$a1}{off}{$a2}{rvs}{$be}{yellow}{$b8}{white}{$a1}{off}{$a2}{rvs}{$bf}{yellow}{$b8}";
503 PRINT"{white}{$a1}{yellow}{$b8}{white}{$a1}{yellow}{$b8}{white}{$a1}{yellow}{$b8}{$b8}{$b8}{white}{$a1}{yellow}{$b8}{$b8}{$b8}{white}{$a1}{yellow}{$b8}{white}{$a1}{yellow}{$b8}{$b8}{$b8}{white}{$a1}{off}{$a2}{$bb}{yellow}{rvs}{$b8}{white}{off}";
504 PRINT"{$ac}{rvs}{$bc}{$bc}{yellow}{$b8}{$b8}{lightgray}{off}   {green}{rvs}{$b7}{$b7}{white}{$a1}{green}{$b7}{white}{$a1}{green}{$b7}{white}{$a1}{green}{$b7}{$b7}{$b7}{white}{off}{$bc}{$a2}{rvs}{$bf}{green}{$b7}{white}{$a1}";
505 PRINT"{off}{$a2}{$a2}{green}{rvs}{$b7}{white}{$a1}{off}{$a2}{$a2}{green}{rvs}{$b7}{white}{off}{$bc}{$a2}{rvs}{$bf}{green}{$b7}{$b7}{$b7}{white}{off}{$bc}{$a2}{rvs}{$bf}{green}{$b7}{$b7}{$b7}{white}{off}{$a1}{green}{rvs}{$b7}";
506 PRINT"{$b7}{lightgray}{off}   {blue}{rvs}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}{$a3}";
507 PRINT"{$a3}{$a3}{$a3}{$a3}{$a3}{lightgray}{off}"
510 PRINT"{white} * * NOW BOOTING APOLLO64 BBS {yellow}V1.1{white} * *"
520 PRINT"{down}{lightgray}   COPYRIGHT (C) 2026 BY JEFF HEATON"
530 PRINT"{lightblue}   LGPL V3  {white}-  {cyan}WWW.HEATONRESEARCH.COM{$90}{home}"
590 REM LOAD RESTARTS THIS PROGRAM WITH A=1
600 A=1:LOAD"INTERFACE",8,1
610 POKE833,0:POKE2040,0:POKE2048,0
620 SYS49152:POKE54296,0
625 REM PUT LOAD AND RUN ON THE TWO READY LINES
630 PRINT"{home}{white}{down}{down}{down}LOAD"CHR$(34)"+APOLLO64"CHR$(34)",8"
640 PRINT"{down}{down}{down}{down}RUN{home}"
645 REM MOVE BASIC ABOVE BUFFERS TO $0F01
650 POKE44,15:POKE3840,0
655 REM QUEUE RETURN FOR EACH COMMAND
660 POKE631,13:POKE632,13:POKE198,2:END
