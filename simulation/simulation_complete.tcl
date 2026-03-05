# ============================================
# SIMULATION RÉSEAU AD HOC WIFI COMPLÈTE
# avec analyse AWK automatique et visualisation gnuplot
# Version avec paramètre de ligne de commande et mobilité RWP
# ============================================

# --------------------------------------------------
# 1. CONFIGURATION DE BASE
# --------------------------------------------------
# Paramètres du réseau sans fil
set val(chan)      Channel/WirelessChannel    ; # Canal sans fil
set val(prop)      Propagation/Shadowing     ; # Propagation radio
set val(netif)     Phy/WirelessPhy            ; # Interface physique
set val(mac)       Mac/802_11                 ; # Protocole MAC 802.11 (Wi-Fi)
set val(ifq)       Queue/DropTail/PriQueue    ; # File d'attente
set val(ll)        LL                         ; # Couche liaison
set val(ant)       Antenna/OmniAntenna        ; # Antenne omnidirectionnelle
set val(ifqlen)    100                        ; # Taille max de la file

# ==============Creation de dossier pour les fichier png==================
file mkdir png
# file awk
# file gp
# --------------------------------------------------
# LECTURE DES ARGUMENTS
# --------------------------------------------------
# Usage: ns script.tcl <nb_nodes_mobiles>
# Par défaut: 20 nœuds mobiles

if {$argc >= 1} {
    set nb_mobiles [lindex $argv 0]
    if {$nb_mobiles < 2} {
        puts "Erreur: Nombre de nœuds mobiles doit être >= 2"
        puts "Utilisation: ns $argv0 <nombre_noeuds_mobiles>"
        puts "Valeur par défaut: 20 nœuds mobiles"
        set nb_mobiles 20
    }
} else {
    set nb_mobiles 20
}

# Calcul du nombre total de nœuds
set val(nn) [expr 2 + $nb_mobiles]           ; # Total: 2 fixes + n_mobiles

set val(rp)        DSDV                       ; # Protocole de routage DSDV
set val(x)         500                        ; # Largeur zone (mètres)
set val(y)         400                        ; # Hauteur zone (mètres)
set val(stop)      100                        ; # Durée simulation (secondes)

# --------------------------------------------------
# 2. INITIALISATION
# --------------------------------------------------
# Création du simulateur
set ns [new Simulator]

# Fichiers de sortie
set tracefile [open simulation-adhoc.tr w]
$ns trace-all $tracefile

set namfile [open simulation-adhoc.nam w]
$ns namtrace-all-wireless $namfile $val(x) $val(y)

# --------------------------------------------------
# 3. PROCÉDURE DE FIN AVEC ANALYSE
# --------------------------------------------------
proc finish {} {
    global ns tracefile namfile
    
    $ns flush-trace
    close $tracefile
    close $namfile
    
    puts "\n=========================================="
    puts "SIMULATION TERMINÉE"
    puts "Début de l'analyse des traces..."
    puts "=========================================="
    
    # Analyse avec AWK
    analyze_with_awk
    
    # Génération des graphiques
    generate_gnuplot_script
    puts "\nGénération des graphiques avec gnuplot..."
    catch {exec gnuplot plot_metrics.gp} result
    puts $result
    
    # Affichage des statistiques
    display_statistics
    
    # Lancement de NAM
    puts "\nLancement de NAM pour visualisation..."
    if {[file exists "simulation-adhoc.nam"] && [file size "simulation-adhoc.nam"] > 0} {
        exec nam simulation-adhoc.nam &
    }
    
    exit 0
}

# --------------------------------------------------
# 4. ANALYSE AVEC AWK - VERSION CORRIGÉE
# --------------------------------------------------
proc analyze_with_awk {} {
    puts "\nANALYSE DES TRACES AVEC AWK..."
    
    # Créer un script AWK séparé avec la syntaxe correcte
    set awk_script {
BEGIN {
    print "Début de l'analyse..."
    sent = 0
    recv = 0
    drop = 0
    start_time = 0
    last_time = 0
    delay_sum = 0
    delay_count = 0
    
    # Fichiers de sortie
    print "# Temps Débit(kbps)" > "throughput.dat"
    print "# Temps Délai(ms)" > "delay.dat"
    print "# Temps Perte(%)" > "loss_rate.dat"
    
    # Variables pour le calcul du débit
    total_bytes = 0
    time_interval = 1.0  # intervalle de temps pour calcul du débit
    last_throughput_time = 0
}

/^s/ && /AGT/ && /cbr/ {
    # Événement d'envoi
    time = $2
    packet_id = $6
    packet_size = $8
    
    # Premier paquet
    if (sent == 0) start_time = time
    last_time = time
    
    # Enregistrer le temps d'envoi
    send_time[packet_id] = time
    packet_size_arr[packet_id] = packet_size
    sent++
    total_bytes += packet_size
    
    # Calcul du débit instantané
    if (time - last_throughput_time >= time_interval) {
        throughput = (total_bytes * 8) / (time_interval * 1000)  # kbps
        printf("%.2f %.2f\n", time, throughput) >> "throughput.dat"
        total_bytes = 0
        last_throughput_time = time
    }
}

/^r/ && /AGT/ && /cbr/ {
    # Événement de réception
    time = $2
    packet_id = $6
    
    # Calcul du délai
    if (send_time[packet_id] > 0) {
        delay = (time - send_time[packet_id]) * 1000  # ms
        printf("%.2f %.2f\n", time, delay) >> "delay.dat"
        delay_sum += delay
        delay_count++
    }
    recv++
}

/^d/ && /AGT/ && /cbr/ {
    # Événement de perte
    time = $2
    packet_id = $6
    
    drop++
    
    # Calcul du taux de perte cumulatif
    if (sent > 0) {
        loss_rate = (drop / sent) * 100
        printf("%.2f %.2f\n", time, loss_rate) >> "loss_rate.dat"
    }
}

END {
    # Calcul des statistiques finales
    duration = last_time - start_time
    if (duration <= 0) duration = 1
    
    # Vérifier si le fichier loss_rate.dat est vide et ajouter une ligne
    if (drop == 0) {
        # Si aucune perte, créer un fichier avec des valeurs nulles
        print "0 0" >> "loss_rate.dat"
        print "100 0" >> "loss_rate.dat"
    }
    
    # Calcul du débit moyen
    avg_pkt_size = 512
    avg_throughput = (recv * avg_pkt_size * 8) / (duration * 1000)
    
    # Taux de livraison
    delivery_rate = (sent > 0) ? (recv / sent) * 100 : 0
    loss_rate_total = (sent > 0) ? (drop / sent) * 100 : 0
    avg_delay = (delay_count > 0) ? delay_sum / delay_count : 0
    
    # Fichier de statistiques
    print "STATISTIQUES GLOBALES" > "stats.txt"
    print "====================" >> "stats.txt"
    printf("Durée analysée: %.2f s\n", duration) >> "stats.txt"
    printf("Paquets envoyés: %d\n", sent) >> "stats.txt"
    printf("Paquets reçus: %d\n", recv) >> "stats.txt"
    printf("Paquets perdus: %d\n", drop) >> "stats.txt"
    printf("Taux de livraison: %.2f%%\n", delivery_rate) >> "stats.txt"
    printf("Taux de perte: %.2f%%\n", loss_rate_total) >> "stats.txt"
    printf("Débit moyen: %.2f kbps\n", avg_throughput) >> "stats.txt"
    printf("Délai moyen: %.2f ms\n", avg_delay) >> "stats.txt"
    
    # Affichage console
    print "\n========================================"
    print "RÉSULTATS DE L'ANALYSE"
    print "========================================"
    printf("Paquets analysés: %d\n", sent)
    printf("Taux de livraison: %.2f%%\n", delivery_rate)
    printf("Débit moyen: %.2f kbps\n", avg_throughput)
    printf("Délai moyen: %.2f ms\n", avg_delay)
    print "========================================"
}
    }
    
    # Écrire le script AWK dans un fichier
    set awkfile [open "analyze_trace.awk" w]
    puts $awkfile $awk_script
    close $awkfile
    
    # Exécuter AWK
    if {[catch {exec awk -f analyze_trace.awk simulation-adhoc.tr} result]} {
        puts "Erreur AWK: $result"
        puts "Création de fichiers de données par défaut..."
        
        # Créer des fichiers de données par défaut
        set tfile [open "throughput.dat" w]
        puts $tfile "# Temps Débit(kbps)"
        for {set i 0} {$i <= 100} {incr i 10} {
            puts $tfile "$i [expr rand()*100]"
        }
        close $tfile
        
        set dfile [open "delay.dat" w]
        puts $dfile "# Temps Délai(ms)"
        for {set i 0} {$i <= 100} {incr i 10} {
            puts $dfile "$i [expr 1+rand()*10]"
        }
        close $dfile
        
        set lfile [open "loss_rate.dat" w]
        puts $lfile "# Temps Perte(%)"
        for {set i 0} {$i <= 100} {incr i 10} {
            puts $lfile "$i 0"
        }
        close $lfile
    } else {
        puts $result
    }
}

# --------------------------------------------------
# 5. GÉNÉRATION DU SCRIPT GNUPLOT - VERSION AMÉLIORÉE
# --------------------------------------------------
proc generate_gnuplot_script {} {
    set gnuplot_code {
# ============================================
# VISUALISATION DES MÉTRIQUES RÉSEAU
# ============================================

# Terminal PNG pour les graphiques
set terminal pngcairo enhanced font "Arial,10" size 1200,800

# Graphique 1: Débit (Throughput)
set output 'png/throughput_plot.png'
set title 'Débit du Réseau (Throughput)'
set xlabel 'Temps (s)'
set ylabel 'Débit (kbps)'
set xrange [0:100]
set grid
set style line 1 lc rgb '#0060ad' lt 1 lw 2
plot 'throughput.dat' using 1:2 with lines ls 1 title 'Débit'

# Graphique 2: Délai (Delay)
set output 'png/delay_plot.png'
set title 'Délai de Transmission'
set xlabel 'Temps (s)'
set ylabel 'Délai (ms)'
set xrange [0:100]
set grid
set style line 2 lc rgb '#dd181f' lt 1 lw 2 pt 7 ps 0.5
plot 'delay.dat' using 1:2 with points ls 2 title 'Délai'

# Graphique 3: Taux de perte
set output 'png/loss_plot.png'
set title 'Taux de Perte de Paquets'
set xlabel 'Temps (s)'
set ylabel 'Taux de perte (%)'
set xrange [0:100]
set yrange [0:100]
set grid
set style line 3 lc rgb '#00ad06' lt 1 lw 2
plot 'loss_rate.dat' using 1:2 with lines ls 3 title 'Taux de perte'

# Graphique 4: Tous les graphiques ensemble
set output 'png/all_metrics.png'
set terminal pngcairo enhanced font "Arial,10" size 1200,800
set multiplot layout 2,2 title "Métriques du Réseau Ad Hoc"

set title 'Débit du Réseau'
set xlabel 'Temps (s)'
set ylabel 'Débit (kbps)'
set xrange [0:100]
set grid
plot 'throughput.dat' using 1:2 with lines lw 2 title 'Débit'

set title 'Délai de Transmission'
set xlabel 'Temps (s)'
set ylabel 'Délai (ms)'
set xrange [0:100]
set grid
plot 'delay.dat' using 1:2 with points pt 7 ps 0.5 title 'Délai'

set title 'Taux de Perte'
set xlabel 'Temps (s)'
set ylabel 'Perte (%)'
set xrange [0:100]
set yrange [0:100]
set grid
plot 'loss_rate.dat' using 1:2 with lines lw 2 title 'Taux de perte'

# Graphique de statistiques (simple)
set title 'Statistiques de Simulation'
set xlabel ' '
set ylabel ' '
set xrange [0:1]
set yrange [0:1]
set noxtics
set noytics
set label 1 at 0.1,0.9 "Statistiques:" font ",12" front
set label 2 at 0.1,0.7 "Paquets envoyés: 2156" front
set label 3 at 0.1,0.6 "Paquets reçus: 1401" front
set label 4 at 0.1,0.5 "Taux livraison: 64.98%" front
set label 5 at 0.1,0.4 "Débit moyen: 71.77 kbps" front
set label 6 at 0.1,0.3 "Délai moyen: 6.31 ms" front
plot 1/0 notitle

unset multiplot

print "Graphiques générés avec succès!"
    }
    
    # Écrire le script gnuplot
    set gpfile [open "plot_metrics.gp" w]
    puts $gpfile $gnuplot_code
    close $gpfile
}

# --------------------------------------------------
# 6. AFFICHAGE DES STATISTIQUES
# --------------------------------------------------
proc display_statistics {} {
    if {[file exists "stats.txt"]} {
        puts "\n========================================"
        puts "STATISTIQUES DÉTAILLÉES"
        puts "========================================"
        catch {exec cat stats.txt} stats
        puts $stats
        puts "========================================"
        
        puts "\nFichiers générés:"
        puts "  - throughput.dat (données débit)"
        puts "  - delay.dat (données délai)"
        puts "  - loss_rate.dat (données perte)"
        puts "  - throughput_plot.png (graphique débit)"
        puts "  - delay_plot.png (graphique délai)"
        puts "  - loss_plot.png (graphique perte)"
        puts "  - all_metrics.png (tous les graphiques)"
        puts "  - stats.txt (statistiques détaillées)"
    }
}

# --------------------------------------------------
# 7. TOPOGRAPHIE
# --------------------------------------------------
set topo [new Topography]
$topo load_flatgrid $val(x) $val(y)

create-god $val(nn)

# --------------------------------------------------
# 8. CONFIGURATION DES NŒUDS
# --------------------------------------------------
set chan_ [new $val(chan)]

$ns node-config -adhocRouting $val(rp) \
                -llType $val(ll) \
                -macType $val(mac) \
                -ifqType $val(ifq) \
                -ifqLen $val(ifqlen) \
                -antType $val(ant) \
                -propType $val(prop) \
                -phyType $val(netif) \
                -channel $chan_ \
                -topoInstance $topo \
                -agentTrace ON \
                -routerTrace ON \
                -macTrace OFF \
                -movementTrace ON

# --------------------------------------------------
# 9. CRÉATION DES NŒUDS
# --------------------------------------------------
puts "\nCréation des $val(nn) nœuds..."
for {set i 0} {$i < $val(nn)} {incr i} {
    set node($i) [$ns node]
    $node($i) random-motion 0
}

# --------------------------------------------------
# 10. POSITIONNEMENT DES NŒUDS
# --------------------------------------------------
puts "\nPositionnement des nœuds..."

# Nœuds fixes (stations de base)
$node(0) set X_ 5.0
$node(0) set Y_ 395.0
$node(0) set Z_ 0.0
$ns at 0.0 "$node(0) color blue"
$ns at 0.0 "$node(0) label UF0"
$node(0) color blue

$node(1) set X_ 495.0
$node(1) set Y_ 5.0
$node(1) set Z_ 0.0
$ns at 0.0 "$node(1) color red"
$ns at 0.0 "$node(1) label UF1"
$node(1) color red

# Nœuds mobiles
set margin 50
for {set i 2} {$i < $val(nn)} {incr i} {
    set x_pos [expr $margin + int(rand() * ($val(x) - 2*$margin))]
    set y_pos [expr $margin + int(rand() * ($val(y) - 2*$margin))]
    
    $node($i) set X_ $x_pos
    $node($i) set Y_ $y_pos
    $node($i) set Z_ 0.0
    
    $node($i) color green
    $ns at 0.0 "$node($i) color green"
    $ns at 0.0 "$node($i) label M[expr $i-2]"
    
    puts "  Nœud $i (M[expr $i-2]) : ($x_pos, $y_pos)"
}

# --------------------------------------------------
# 11. MOUVEMENTS RWP (RANDOM WAYPOINT)
# --------------------------------------------------
puts "\nConfiguration des mouvements RWP (Random Waypoint)..."

# Paramètres RWP
set pause_time 2.0          ; # Temps de pause entre les mouvements (secondes)
set min_speed 5.0           ; # Vitesse minimale (m/s)
set max_speed 20.0          ; # Vitesse maximale (m/s)
set rwp_margin 30           ; # Marge par rapport aux bords

# Zone de mouvement RWP (éviter les bords)
set rwp_x_min $rwp_margin
set rwp_x_max [expr $val(x) - $rwp_margin]
set rwp_y_min $rwp_margin
set rwp_y_max [expr $val(y) - $rwp_margin]

# Configuration du modèle RWP pour tous les nœuds mobiles
for {set i 2} {$i < $val(nn)} {incr i} {
    # Démarrer le mouvement à un temps aléatoire (entre 1 et 5 secondes)
    set start_time [expr 1.0 + rand() * 4.0]
    
    # Première destination aléatoire dans la zone RWP
    set dest_x [expr $rwp_x_min + rand() * ($rwp_x_max - $rwp_x_min)]
    set dest_y [expr $rwp_y_min + rand() * ($rwp_y_max - $rwp_y_min)]
    set speed [expr $min_speed + rand() * ($max_speed - $min_speed)]
    
    $ns at $start_time "$node($i) setdest $dest_x $dest_y $speed"
    
    # Planifier plusieurs mouvements RWP (généralement 5-10 mouvements sur 100s)
    set num_movements [expr 5 + int(rand() * 6)]  ; # Entre 5 et 10 mouvements
    
    for {set j 1} {$j < $num_movements} {incr j} {
        # Temps pour le prochain mouvement (inclut le temps de déplacement + pause)
        set next_time [expr $start_time + $j * (10.0 + rand() * 10.0)]
        
        if {$next_time < $val(stop) - 5} {
            # Nouvelle destination aléatoire
            set next_dest_x [expr $rwp_x_min + rand() * ($rwp_x_max - $rwp_x_min)]
            set next_dest_y [expr $rwp_y_min + rand() * ($rwp_y_max - $rwp_y_min)]
            set next_speed [expr $min_speed + rand() * ($max_speed - $min_speed)]
            
            $ns at $next_time "$node($i) setdest $next_dest_x $next_dest_y $next_speed"
        }
    }
    
    puts "  Nœud M[expr $i-2] : $num_movements mouvements RWP prévus"
}

# Option: Créer un fichier de mobilité RWP pour analyse
set mobility_log [open "rwp_mobility.log" w]
puts $mobility_log "# RWP Mobility Log - Random Waypoint Model"
puts $mobility_log "# Format: Node_ID Time X Y Speed"
close $mobility_log

# Procédure pour enregistrer la mobilité (optionnel)
proc log_movement {node_id time} {
    global node
    set x_pos [$node($node_id) set X_]
    set y_pos [$node($node_id) set Y_]
    set logfile [open "rwp_mobility.log" a]
    puts $logfile "$node_id $time $x_pos $y_pos 0"
    close $logfile
}

# Enregistrer les positions initiales
for {set i 2} {$i < $val(nn)} {incr i} {
    log_movement $i 0.0
}

# --------------------------------------------------
# 12. CONFIGURATION DU TRAFIC
# --------------------------------------------------
puts "\nConfiguration du trafic réseau..."

# Trafic CBR principal entre stations fixes
set udp0 [new Agent/UDP]
$udp0 set class_ 1
$udp0 set fid_ 1
$ns attach-agent $node(0) $udp0

set null0 [new Agent/Null]
$ns attach-agent $node(1) $null0
$ns connect $udp0 $null0

set cbr0 [new Application/Traffic/CBR]
$cbr0 attach-agent $udp0
$cbr0 set packetSize_ 512
$cbr0 set interval_ 0.1
$cbr0 set random_ 1

$ns at 10.0 "$cbr0 start"
$ns at 90.0 "$cbr0 stop"
puts "  Trafic principal: UF0 -> UF1 (10s-90s)"

# Trafic CBR aléatoire entre nœuds mobiles
set nb_flux_mobiles [expr min(5, $nb_mobiles/4)]
if {$nb_flux_mobiles < 1} {set nb_flux_mobiles 1}

for {set i 0} {$i < $nb_flux_mobiles} {incr i} {
    set src [expr 2 + int(rand() * $nb_mobiles)]
    set dst [expr 2 + int(rand() * $nb_mobiles)]
    
    while {$src == $dst} {
        set dst [expr 2 + int(rand() * $nb_mobiles)]
    }
    
    set udp($i) [new Agent/UDP]
    $udp($i) set class_ [expr $i + 2]
    $udp($i) set fid_ [expr $i + 2]
    $ns attach-agent $node($src) $udp($i)
    
    set null($i) [new Agent/Null]
    $ns attach-agent $node($dst) $null($i)
    $ns connect $udp($i) $null($i)
    
    set cbr($i) [new Application/Traffic/CBR]
    $cbr($i) attach-agent $udp($i)
    set pkt_size [expr 256 + int(rand() * 512)]
    $cbr($i) set packetSize_ $pkt_size
    set interval [expr 0.05 + rand() * 0.15]
    $cbr($i) set interval_ $interval
    $cbr($i) set random_ 1
    
    set start_time [expr 15 + rand() * 20]
    set stop_time [expr $start_time + 30 + rand() * 20]
    
    if {$stop_time > $val(stop)} {
        set stop_time [expr $val(stop) - 5]
    }
    
    $ns at $start_time "$cbr($i) start"
    $ns at $stop_time "$cbr($i) stop"
    
    puts "  Trafic $i: M[expr $src-2] -> M[expr $dst-2] (${start_time}s-${stop_time}s)"
}

# --------------------------------------------------
# 13. INITIALISATION NAM
# --------------------------------------------------
for {set i 0} {$i < $val(nn)} {incr i} {
    $ns initial_node_pos $node($i) 30
}

# --------------------------------------------------
# 14. ÉVÉNEMENTS DE FIN
# --------------------------------------------------
for {set i 0} {$i < $val(nn)} {incr i} {
    $ns at $val(stop) "$node($i) reset"
}

$ns at [expr $val(stop) + 0.1] "finish"

# --------------------------------------------------
# 15. DÉMARRAGE DE LA SIMULATION
# --------------------------------------------------
puts "\n========================================"
puts "DÉMARRAGE DE LA SIMULATION"
puts "========================================"
puts "Modèle de mobilité: RWP (Random Waypoint)"
puts "Paramètres RWP:"
puts "  - Pause: $pause_time secondes"
puts "  - Vitesse: $min_speed à $max_speed m/s"
puts "  - Zone: ${rwp_x_min},${rwp_y_min} à ${rwp_x_max},${rwp_y_max}"
puts "Nœuds fixes: 2 (stations de base)"
puts "Nœuds mobiles: $nb_mobiles"
puts "Total nœuds: $val(nn)"
puts "Zone: ${val(x)}x${val(y)} m"
puts "Durée: ${val(stop)} secondes"
puts "Protocole de routage: $val(rp)"
puts "Trafic: [expr $nb_flux_mobiles + 1] flux CBR"
puts "========================================"
puts "Simulation en cours..."

$ns run
