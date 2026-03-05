#!/bin/bash

# ============================================
# SCRIPT D'ANALYSE ET TRACÉ DE COURBE
# Lance les simulations et trace directement la courbe
# ============================================

# Configuration
SCRIPT_TCL="simulation_complete.tcl"
COURBE_FILE="courbe.txt"
DATA_FILE="donnees_moyennes.txt"
GNUPLOT_SCRIPT="trace_courbe.gp"

# Nombres de nœuds à tester
NODES_LIST="10 15 20 25 30 35 40 45 50"

# Couleurs pour une meilleure visibilité
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${BLUE}===========================================${NC}"
echo -e "${BLUE}DÉMARRAGE DE L'ANALYSE COMPARATIVE${NC}"
echo -e "${BLUE}===========================================${NC}"


	#===================Creation des dossiers================
	mkdir -p nam traces

# Fonction pour calculer le temps moyen de transmission
calculer_temps_moyen() {
    local trace_file=$1
    
    awk '
    BEGIN {
        sent = 0
        recv = 0
        delay_sum = 0
        start_time = 0
        last_time = 0
    }
    
    /^s/ && /AGT/ && /cbr/ {
        time = $2
        packet_id = $6
        
        if (sent == 0) start_time = time
        last_time = time
        send_time[packet_id] = time
        sent++
    }
    
    /^r/ && /AGT/ && /cbr/ {
        time = $2
        packet_id = $6
        
        if (send_time[packet_id] > 0) {
            delay = time - send_time[packet_id]
            delay_sum += delay
            recv++
        }
    }
    
    END {
        if (recv > 0) {
            avg_delay = delay_sum / recv
            printf "%.6f\n", avg_delay
        } else {
            printf "0.000000\n"
        }
    }
    ' "$trace_file"
}

# Fonction pour exécuter une simulation
executer_simulation() {
    local nodes=$1
    
    echo -e "${YELLOW}▶ Simulation avec $nodes nœuds intermédiaires${NC}"
    
    # Nettoyer les anciens fichiers
    rm -f simulation-adhoc.tr simulation-adhoc.nam
    
    # Exécuter la simulation
    echo -e "  Exécution de ns $SCRIPT_TCL $nodes..."
    if ns $SCRIPT_TCL $nodes > /dev/null 2>&1; then
        if [ -f "simulation-adhoc.tr" ]; then
            # Calculer le temps moyen
            temps_moyen=$(calculer_temps_moyen "simulation-adhoc.tr")
            
		#=======Copie_des_ficher_nam_et_traces==========
		cp -f simulation-adhoc.tr ./traces/sim$1.tr
        	cp -f simulation-adhoc.nam ./nam/sim$1.nam

            # Sauvegarder les résultats intermédiaires
            echo "$nodes $temps_moyen" >> $DATA_FILE
            
            echo -e "  ${GREEN}✓ Succès${NC} - Temps moyen: ${temps_moyen}s"
            return 0
        else
            echo -e "  ${RED}✗ Échec${NC} - Fichier trace non généré"
            echo "$nodes 0.000000" >> $DATA_FILE
            return 1
        fi
    else
        echo -e "  ${RED}✗ Échec${NC} - Simulation a échoué"
        echo "$nodes 0.000000" >> $DATA_FILE
        return 1
    fi
}

# Fonction pour générer le script gnuplot
generer_script_gnuplot() {
    cat > $GNUPLOT_SCRIPT << 'EOF'
# ============================================
# TRACÉ DE LA COURBE DE PERFORMANCE
# ============================================

# Configuration générale
set terminal pngcairo enhanced font "Arial,12" size 1200,800
set output 'courbe_performance.png'

# Titres et labels
set title 'Évolution du Temps de Transmission Moyen'
set title font "Arial,16"
set xlabel 'Nombre de Nœuds Intermédiaires' font "Arial,12"
set ylabel 'Temps Moyen (s)' font "Arial,12"

# Grille
set grid xtics ytics lt 0 lw 1 lc rgb "#e0e0e0"
set grid mxtics mytics

# Style de la courbe
set style line 1 lc rgb '#1E90FF' lt 1 lw 3 pt 7 ps 1.5   # Blue
set style line 2 lc rgb '#FF4500' lt 1 lw 3 pt 9 ps 1.5   # Red
set style line 3 lc rgb '#32CD32' lt 1 lw 3 pt 5 ps 1.5   # Green

# Échelle
set xrange [5:55]
set xtics 5
set yrange [0:*]
set autoscale y

# Légende
set key top left box opaque

# Tracer la courbe
plot 'courbe.txt' using 1:2 with linespoints ls 1 title 'Temps moyen', \
     '' using 1:2 smooth bezier ls 2 title 'Tendance (bezier)', \
     '' using 1:2:($2*0.1) with yerrorbars ls 3 title 'Variation'

# Ajouter des annotations si disponibles
if (exists("STATS_avg_x")) {
    set label sprintf("Tendance: %.4fs/nœud", STATS_slope) at 15, STATS_min_y+0.1
}

print "Graphique généré: courbe_performance.png"
EOF
}

# Fonction pour tracer la courbe avec gnuplot
tracer_courbe() {
    echo -e "\n${BLUE}Génération du graphique...${NC}"
    
    # Générer le script gnuplot
    generer_script_gnuplot
    
    # Tracer la courbe avec gnuplot
    if command -v gnuplot > /dev/null 2>&1; then
        gnuplot $GNUPLOT_SCRIPT 2>/dev/null
        
        if [ -f "courbe_performance.png" ]; then
            echo -e "${GREEN}✓ Graphique généré avec succès!${NC}"
            echo -e "  Fichier: courbe_performance.png"
            
            # Afficher un aperçu si possible
            if command -v display > /dev/null 2>&1; then
                echo -e "\n${YELLOW}Ouverture du graphique...${NC}"
                display courbe_performance.png &
            elif command -v feh > /dev/null 2>&1; then
                feh courbe_performance.png &
            elif command -v eog > /dev/null 2>&1; then
                eog courbe_performance.png &
            fi
        else
            echo -e "${RED}✗ Erreur lors de la génération du graphique${NC}"
        fi
    else
        echo -e "${RED}✗ Gnuplot n'est pas installé${NC}"
        echo "Installez-le avec: sudo apt-get install gnuplot"
    fi
}

# Fonction pour afficher un résumé
afficher_resume() {
    echo -e "\n${BLUE}===========================================${NC}"
    echo -e "${BLUE}RÉSUMÉ DES RÉSULTATS${NC}"
    echo -e "${BLUE}===========================================${NC}"
    
    if [ -f "$COURBE_FILE" ]; then
        echo -e "\n${YELLOW}Données collectées:${NC}"
        echo -e "Nœuds\tTemps(s)"
        echo -e "----------------"
        awk '!/^#/ {printf "%d\t%.6f\n", $1, $2}' $COURBE_FILE
        
        # Calculer les statistiques
        echo -e "\n${YELLOW}Statistiques:${NC}"
        awk '!/^#/ {
            sum+=$2; sumsq+=$2*$2; count++;
            if(min=="" || $2<min) min=$2;
            if($2>max) max=$2;
        }
        END {
            if(count>0) {
                avg=sum/count;
                stddev=sqrt(sumsq/count - avg*avg);
                printf "Moyenne: %.6f s\n", avg;
                printf "Écart-type: %.6f s\n", stddev;
                printf "Minimum: %.6f s\n", min;
                printf "Maximum: %.6f s\n", max;
            }
        }' $COURBE_FILE
    fi
}

# Fonction principale
main() {
    # Vérifier les prérequis
    if [ ! -f "$SCRIPT_TCL" ]; then
        echo -e "${RED}✗ Erreur: Le fichier TCL '$SCRIPT_TCL' n'existe pas!${NC}"
        exit 1
    fi
    
    if ! command -v ns > /dev/null 2>&1; then
        echo -e "${RED}✗ Erreur: ns-2 n'est pas installé!${NC}"
        echo "Installez-le avec: sudo apt-get install ns2"
        exit 1
    fi
    
    # Nettoyer les anciens fichiers
    rm -f $COURBE_FILE $DATA_FILE
    
    # Créer le fichier de sortie avec en-tête
    echo "# Nombre_de_noeuds_intermediaires Temps_moyen(s)" > $COURBE_FILE
    echo "#" >> $COURBE_FILE
    echo "# Données générées le: $(date)" >> $COURBE_FILE
    echo "#" >> $COURBE_FILE
    
    # Fichier temporaire pour les données
    > $DATA_FILE
    
    echo -e "${GREEN}Démarré à: $(date)${NC}"
    echo -e "Nombre total de simulations: $(echo $NODES_LIST | wc -w)"
    echo -e "Estimation du temps: ~5 minutes\n"
    
    # Lancer les simulations pour chaque nombre de nœuds
    for nodes in $NODES_LIST; do
        # Mesurer le temps d'exécution
        start_time=$(date +%s)
        
        executer_simulation $nodes
        
        end_time=$(date +%s)
        duration=$((end_time - start_time))
        
        echo -e "  Temps écoulé: ${duration}s\n"
        
        # Petite pause entre les simulations
        sleep 2
    done
    
    # Trier les données par nombre de nœuds
    sort -n $DATA_FILE >> $COURBE_FILE
    
    # Afficher le résumé
    afficher_resume
    
    # Tracer la courbe
    tracer_courbe
    
    # Nettoyer les fichiers temporaires
    rm -f $DATA_FILE $GNUPLOT_SCRIPT
    
    echo -e "\n${GREEN}===========================================${NC}"
    echo -e "${GREEN}ANALYSE TERMINÉE!${NC}"
    echo -e "${GREEN}===========================================${NC}"
    echo -e "\nFichiers générés:"
    echo -e "  - ${COURBE_FILE} : Données des temps moyens"
    echo -e "  - courbe_performance.png : Graphique de la courbe"
    
    # Copier le fichier de courbe avec un format simple
    cp $COURBE_FILE resultats_finals.txt
    echo -e "\nDonnées disponibles dans: resultats_finals.txt"
}

# Exécuter la fonction principale
main "$@"
