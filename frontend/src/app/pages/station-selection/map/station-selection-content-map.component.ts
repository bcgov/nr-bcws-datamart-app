import {
    AfterViewInit,
    ApplicationRef,
    ChangeDetectionStrategy,
    Component,
    ElementRef,
    EnvironmentInjector,
    OnDestroy,
    createComponent,
    inject
} from '@angular/core';
// import * as L from 'leaflet';
import { SnackbarUtilService } from '@bcgov/nr-ngx-component-lib';
import { Subscription } from 'rxjs';
import { StationSelectionContentMapInformationPanelComponent } from './information-panel/station-selection-content-map-information-panel.component';
import { SelectedWeatherStationsService } from '../../../services/selected-weather-stations.service';
import { WeatherStationFeature, WeatherStationService } from '../../../services/weather-station.service';
import { loadFailureMessage } from '../../../util';

declare const SMK: any;

declare global {
    interface Window {
        weatherStationPopup: (reading: any) => string;
    }
}

@Component({
    selector: 'station-selection-content-map',
    template: '',
    styleUrl: './station-selection-content-map.component.scss',
    changeDetection: ChangeDetectionStrategy.Eager,
    host: {
        'aria-label': 'Weather station map'
    }
})
export class StationSelectionContentMapComponent implements AfterViewInit, OnDestroy {
    appRef = inject( ApplicationRef )
    environmentInjector = inject( EnvironmentInjector )
    weatherStationService = inject( WeatherStationService )
    selectedWeatherStationsService = inject( SelectedWeatherStationsService )
    snackbarUtilService = inject( SnackbarUtilService )
    elementRef = inject( ElementRef )

    smk: any;
    stationLayer: { [key:string]: any } = {}
    activeStationId?: string|null
    stationWasSelected?: string[] 
    stationsSubscription?: Subscription
    selectedStationsSubscription?: Subscription

    constructor() {
        window.weatherStationPopup = ( feature: any ): string => {
            if ( feature ) {
                setTimeout(() => {
                    this.buildPopup( feature );
                }, 100);

                return 'Loading...';
            }

            return 'Station not found';
        };
    }

    ngAfterViewInit() {
        Promise.resolve()
            .then( () => {
                // SMK/Leaflet initialization can fail during Angular HMR
                // if the container is initialized before the browser has
                // completed the current render cycle.
                return new Promise<void>( res => requestAnimationFrame( () => res() ) )
            } )
            .then( () => {
                return SMK.INIT({
                    containerSel: this.elementRef.nativeElement,
                    config: ['./assets/smk/station-selection-config.json', '?'],
                } )
            } )
            .then( ( smk ) => {
                this.smk = smk

                this.stationsSubscription = this.weatherStationService.stations$.subscribe( (stations) => {
                    this.loadLayer( 'weather-stations', {
                        "type": "FeatureCollection",
                        "features": stations
                    } )
                    .then( () => {
                        if ( this.stationWasSelected ) {
                            this.stationWasSelected.forEach( id => {
                                this.toggleStationSelected( id, true )
                            } )
                        }
                    } )
                } )

                this.selectedStationsSubscription = this.selectedWeatherStationsService.selectedStations$.subscribe((stations) => {
                    if ( this.stationWasSelected ) {
                        this.stationWasSelected.forEach( id => {
                            this.toggleStationSelected( id, false )
                        } )
                    }

                    this.stationWasSelected = stations.map( s => s.properties.WEATHER_STATION_GUID )

                    this.stationWasSelected.forEach( id => {
                        this.toggleStationSelected( id, true )
                    } )
                });

                this.smk.$viewer.lassoed.addedFeatures( ( ev:any ) => {
                    this.selectedWeatherStationsService.addStations( ev.features )
                    if ( ev.features.length == 1 ) {
                        this.snackbarUtilService.successful( 'Selected 1 station', 2000 )
                    }
                    else {
                        this.snackbarUtilService.successful( 'Selected ' + ev.features.length + ' stations', 2000 )
                    }
                } )

                this.smk.$viewer.map.on( 'lasso.finished', (event:any) => {
                    if ( event.layers.length == 0 ) {
                        this.snackbarUtilService.information( 'No stations found in this area', 2000 )
                    }
                } )

                this.smk.on( 'SelectLassoListTool', {
                    'activate': () => {
                        if ( this.smk.$tool.SelectLassoListTool.active ) {
                            this.snackbarUtilService.information( 'Draw an area on the map to select stations', 2000 )
                        }
                    }
                } )
            } )
            .catch( err => {
                console.warn( 'map initialization failed', err )
                this.snackbarUtilService.error( loadFailureMessage( [ 'map' ] ) )
            } )
    }

    ngOnDestroy(): void {
        if ( this.stationsSubscription ) this.stationsSubscription.unsubscribe
        if ( this.selectedStationsSubscription ) this.selectedStationsSubscription.unsubscribe
    }

    loadLayer( layerId: string, featureCollection: any ): Promise<void> {
        return Promise.resolve()
            .then( () => {
                this.smk.$viewer.displayContext.layers.setItemVisible( layerId, true )

                return this.smk.$viewer.refreshLayers()
            } )
            .then( () => {
                // clear and load together, so overlapping calls can't leave duplicate markers
                this.smk.$viewer.layerId[ layerId ].clear()
                this.smk.$viewer.layerId[ layerId ].loadLayer( featureCollection )

                this.stationLayer = {}
                this.smk.$viewer.visibleLayer[ layerId ].getLayers().forEach( (featureLayer:any) => {
                    let key: string = featureLayer.feature.properties.WEATHER_STATION_GUID
                    this.stationLayer[ key ] = featureLayer
                } )

                // the markers are new, so highlight the active station again if it is still shown
                if ( this.activeStationId ) this.toggleStationClass( this.activeStationId, 'active', true )
            } )
    }

    toggleStationActive( id: string|null, toggle: boolean ) {
        if ( this.activeStationId ) this.toggleStationClass( this.activeStationId, 'active', false )
        if ( id ) this.toggleStationClass( id, 'active', toggle )
        this.activeStationId = id
    }

    toggleStationSelected( id: string, toggle: boolean ) {
        this.toggleStationClass( id, 'selected', toggle )
    }

    // the station may have no marker, if it was removed by the current filter
    private toggleStationClass( id: string, className: string, toggle: boolean ) {
        this.stationLayer[ id ]?._icon?.classList.toggle( className, toggle )
    }

    private monitorPopupHost(popupHost: HTMLElement): void {
        const observer = new MutationObserver(() => {
            if (!popupHost.isConnected) {
                this.toggleStationActive( null, true )
                observer.disconnect();
            }
        });

        observer.observe(document.body, {
            childList: true,
            subtree: true,
        });
    }

    private buildPopup( feature: any ): void {
        const popupHost = document.getElementById('weatherStationPopup');

        if (!popupHost) {
            return;
        }

        popupHost.innerHTML = '';

        const componentRef = createComponent(StationSelectionContentMapInformationPanelComponent, {
            environmentInjector: this.environmentInjector,
        });

        this.toggleStationActive( feature.properties.WEATHER_STATION_GUID, true )

        componentRef.instance.feature = {
            ...feature,
            type: 'Feature',
            geometry: {
                type: 'Point',
                coordinates: [ feature.properties.LONGITUDE, feature.properties.LATITUDE ]
            }
        }

        this.appRef.attachView(componentRef.hostView);

        this.monitorPopupHost(popupHost);

        popupHost.appendChild(componentRef.location.nativeElement);
    }

    identifyStation( station: WeatherStationFeature ) {
        this.smk.$tool.IdentifyFeatureTool.active = true            
        this.smk.$viewer.identified.clear()
        let ids = this.smk.$viewer.identified.add( "weather-stations", [ station ] )
        this.smk.$viewer.identified.pick( ids[ 0 ] )
        this.smk.$viewer.identified.highlight( ids )
        this.smk.$tool.IdentifyListTool.searchLocation = { map: { latitude: station.properties.LATITUDE, longitude: station.properties.LONGITUDE } }
        this.smk.$tool.IdentifyListTool.displaySearchArea()
    }
}
